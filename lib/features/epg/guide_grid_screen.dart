import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/channel_providers.dart';
import '../../app/epg_provider.dart';
import '../../app/parental_providers.dart';
import '../../core/channel.dart';
import '../../core/channel_prefs.dart';
import '../../core/epg/guide_grid.dart';
import '../../core/epg/programme.dart';
import '../../widgets/back_on_esc.dart';
import '../../widgets/focusable_tile.dart';
import '../live/channel_logo.dart';
import '../live/live_preview.dart';
import '../player/player_screen.dart';
import 'epg_format.dart';
import 'epg_settings_dialog.dart';

const _rowHeight = 64.0;
const _channelWidth = 220.0;
const _rulerHeight = 36.0;

/// Pixels por minuto (meia hora = 180 px).
const _ppm = 6.0;

const _allGroups = 'Todos os canais';
const _favoritesGroup = '★ Favoritos';

void openGuideGrid(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const GuideGridScreen()));

/// Guia em grade: canais nas linhas, horário nas colunas.
class GuideGridScreen extends ConsumerStatefulWidget {
  const GuideGridScreen({super.key});

  @override
  ConsumerState<GuideGridScreen> createState() => _GuideGridScreenState();
}

class _GuideGridScreenState extends ConsumerState<GuideGridScreen> {
  final _gridFocus = FocusNode(debugLabel: 'grade');
  final _vertical = ScrollController();
  String _group = _allGroups;

  /// Linha e horário do cursor.
  int _row = 0;
  late DateTime _cursor = ref.read(clockProvider)();

  /// Deslocamento horizontal da linha do tempo (px).
  double _scrollX = 0;
  Timer? _tick;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _gridFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _gridFocus.dispose();
    _vertical.dispose();
    super.dispose();
  }

  List<String> _groups(List<Channel> withGuide, Set<String> favorites) {
    final seen = <String>{};
    final names = [
      for (final c in withGuide)
        if (seen.add(c.group)) c.group,
    ]..sort();
    return [
      _allGroups,
      if (withGuide.any((c) => favorites.contains(channelKey(c))))
        _favoritesGroup,
      ...names,
    ];
  }

  List<Channel> _rows(List<Channel> withGuide, Set<String> favorites) =>
      switch (_group) {
        _allGroups => withGuide,
        _favoritesGroup => [
          for (final c in withGuide)
            if (favorites.contains(channelKey(c))) c,
        ],
        final g => [
          for (final c in withGuide)
            if (c.group == g) c,
        ],
      };

  double _x(DateTime t, DateTime start) =>
      t.difference(start).inSeconds / 60 * _ppm;

  /// Mantém o programa do cursor dentro da área visível.
  void _reveal(Programme? p, DateTime start, double width) {
    final from = p == null
        ? _x(_cursor, start)
        : math.max(0.0, _x(p.start, start));
    final to = p == null ? from + 120 : _x(p.stop, start);
    final max = math.max(0.0, _x(start.add(kGridSpan), start) - width);
    var x = _scrollX;
    if (from < x) x = from;
    if (math.min(to, from + width - 40) > x + width) {
      x = math.min(to, from + width - 40) - width;
    }
    _scrollX = x.clamp(0.0, max);
  }

  void _revealRow(int row, double height) {
    if (!_vertical.hasClients) return;
    final top = row * _rowHeight;
    final off = _vertical.offset;
    if (top < off) {
      _vertical.jumpTo(top);
    } else if (top + _rowHeight > off + height) {
      _vertical.jumpTo(top + _rowHeight - height);
    }
  }

  Future<void> _openChannel(List<Channel> rows, int index) async {
    if (_opening) return;
    _opening = true;
    await ref.read(activePreviewProvider).stop();
    if (!mounted) return;
    await ref.read(playChannelsProvider)(context, rows, index);
    _opening = false;
    if (mounted) _gridFocus.requestFocus();
  }

  Future<void> _activate(List<Channel> rows, int index, Programme? p) async {
    final now = ref.read(clockProvider)();
    final onAir = p == null || (!p.start.isAfter(now) && now.isBefore(p.stop));
    if (onAir) return _openChannel(rows, index);
    final watch = await showDialog<bool>(
      context: context,
      builder: (ctx) => _ProgrammeDialog(channel: rows[index], programme: p),
    );
    if (watch == true && mounted) return _openChannel(rows, index);
    if (mounted) _gridFocus.requestFocus();
  }

  Future<void> _pickGroup(List<String> groups) async {
    final at = groups.indexOf(_group);
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Categoria'),
        children: [
          for (var i = 0; i < groups.length; i++)
            SimpleDialogOption(
              child: FocusableTile(
                autofocus: i == (at < 0 ? 0 : at),
                selected: i == at,
                onSelect: () => Navigator.pop(ctx, groups[i]),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Text(groups[i]),
                ),
              ),
            ),
        ],
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _group = picked;
        _row = 0;
        _cursor = ref.read(clockProvider)();
        _scrollX = 0;
      });
      if (_vertical.hasClients) _vertical.jumpTo(0);
    }
    if (mounted) _gridFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final channels = ref.watch(channelsProvider).value ?? const <Channel>[];
    final guideAsync = ref.watch(epgProvider);
    final guide = guideAsync.value;
    final favorites =
        ref.watch(channelFavoritesProvider).value?.keys.toSet() ??
        const <String>{};
    final now = ref.watch(clockProvider)();
    final start = gridStart(now);

    final withGuide = guide == null
        ? const <Channel>[]
        : [
            for (final c in channels)
              if (guide.byChannel[c.url]?.isNotEmpty ?? false) c,
          ];
    final groups = _groups(withGuide, favorites);
    if (!groups.contains(_group)) _group = _allGroups;
    final rows = _rows(withGuide, favorites);
    if (_row >= rows.length) _row = math.max(0, rows.length - 1);
    if (_cursor.isBefore(start)) _cursor = start;

    final header = FocusTraversalGroup(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(
          children: [
            FocusableTile(
              onSelect: () => _pickGroup(groups),
              radius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_group),
                    const Icon(Icons.arrow_drop_down, size: 18),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            FocusableTile(
              onSelect: () => showEpgSettingsDialog(context),
              radius: BorderRadius.circular(20),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.settings, size: 18),
                    SizedBox(width: 6),
                    Text('Configurar guia'),
                  ],
                ),
              ),
            ),
            const Spacer(),
            const Flexible(
              child: Text(
                '↑↓ canais · ←→ programas · OK assiste',
                style: TextStyle(color: Brand.textSecondary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );

    Widget body;
    if (guide == null && guideAsync.isLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (rows.isEmpty) {
      body = Center(
        child: Text(
          guide == null
              ? 'Sem guia de programação. Use "Configurar guia" para adicionar.'
              : 'Nenhum canal desta categoria tem programação.',
          style: const TextStyle(color: Brand.textSecondary),
        ),
      );
    } else {
      body = LayoutBuilder(
        builder: (context, box) {
          final width = math.max(100.0, box.maxWidth - _channelWidth);
          final listHeight = box.maxHeight - _rulerHeight;
          final rowProgs = [
            for (final c in rows)
              programmesIn(guide!.byChannel[c.url] ?? const [], start),
          ];
          final current = programmeAt(rowProgs[_row], _cursor);
          _reveal(current, start, width);

          KeyEventResult onKey(FocusNode node, KeyEvent e) {
            if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
              return KeyEventResult.ignored;
            }
            final k = e.logicalKey;
            if (k == LogicalKeyboardKey.arrowDown ||
                k == LogicalKeyboardKey.arrowUp) {
              final next = _row + (k == LogicalKeyboardKey.arrowDown ? 1 : -1);
              // ↑ na primeira linha vai para os botões do topo.
              if (next < 0) return KeyEventResult.ignored;
              if (next >= rows.length) return KeyEventResult.handled;
              setState(() => _row = next);
              _revealRow(next, listHeight);
              return KeyEventResult.handled;
            }
            if (k == LogicalKeyboardKey.arrowRight ||
                k == LogicalKeyboardKey.arrowLeft) {
              final forward = k == LogicalKeyboardKey.arrowRight;
              final n = neighbour(
                rowProgs[_row],
                current,
                _cursor,
                forward: forward,
              );
              if (n != null && n.start.isBefore(start.add(kGridSpan))) {
                setState(() => _cursor = cursorFor(n, start));
              }
              return KeyEventResult.handled;
            }
            if (k == LogicalKeyboardKey.select ||
                k == LogicalKeyboardKey.enter ||
                k == LogicalKeyboardKey.numpadEnter ||
                k == LogicalKeyboardKey.gameButtonA) {
              _activate(rows, _row, current);
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          }

          final nowX = _channelWidth + _x(now, start) - _scrollX;
          return Focus(
            focusNode: _gridFocus,
            onKeyEvent: onKey,
            child: ListenableBuilder(
              listenable: _gridFocus,
              builder: (context, _) => Stack(
                children: [
                  Column(
                    children: [
                      SizedBox(
                        height: _rulerHeight,
                        child: Row(
                          children: [
                            const SizedBox(width: _channelWidth),
                            Expanded(
                              child: _Ruler(
                                start: start,
                                scrollX: _scrollX,
                                x: _x,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          controller: _vertical,
                          itemExtent: _rowHeight,
                          itemCount: rows.length,
                          itemBuilder: (_, i) => _GridRow(
                            channel: rows[i],
                            programmes: rowProgs[i],
                            start: start,
                            now: now,
                            scrollX: _scrollX,
                            x: _x,
                            focused: _gridFocus.hasFocus && i == _row
                                ? (current ?? _noProgramme)
                                : null,
                            onTap: (p) {
                              setState(() {
                                _row = i;
                                if (p != null) _cursor = cursorFor(p, start);
                              });
                              _gridFocus.requestFocus();
                              _activate(rows, i, p);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (nowX > _channelWidth && nowX < box.maxWidth)
                    Positioned(
                      left: nowX - 1,
                      top: _rulerHeight - 6,
                      bottom: 0,
                      child: IgnorePointer(
                        child: Container(width: 2, color: Colors.redAccent),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );
    }

    return BackOnEsc(
      child: Scaffold(
        appBar: AppBar(title: const Text('Guia de programação')),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

/// Marca "linha sem programa com foco".
final _noProgramme = Programme(
  start: DateTime.utc(1970),
  stop: DateTime.utc(1970),
  title: '',
);

class _Ruler extends StatelessWidget {
  const _Ruler({required this.start, required this.scrollX, required this.x});
  final DateTime start;
  final double scrollX;
  final double Function(DateTime, DateTime) x;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Stack(
      children: [
        for (final t in gridSlots(start))
          Positioned(
            left: x(t, start) - scrollX,
            top: 8,
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                hhmm(t),
                style: const TextStyle(
                  color: Brand.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _GridRow extends StatelessWidget {
  const _GridRow({
    required this.channel,
    required this.programmes,
    required this.start,
    required this.now,
    required this.scrollX,
    required this.x,
    required this.focused,
    required this.onTap,
  });
  final Channel channel;
  final List<Programme> programmes;
  final DateTime start;
  final DateTime now;
  final double scrollX;
  final double Function(DateTime, DateTime) x;

  /// Programa com o cursor nesta linha (o marcador vazio = linha sem programa).
  final Programme? focused;
  final ValueChanged<Programme?> onTap;

  @override
  Widget build(BuildContext context) {
    final rowFocused = focused != null;
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0x22FFFFFF))),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => onTap(programmeAt(programmes, now)),
            child: Container(
              width: _channelWidth,
              color: rowFocused ? Brand.surface : null,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 36,
                    child: Text(
                      '${channel.number}',
                      style: const TextStyle(color: Brand.textSecondary),
                    ),
                  ),
                  ChannelLogo(channel: channel, size: 32),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      channel.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ClipRect(
              child: Stack(
                children: [
                  if (programmes.isEmpty)
                    Positioned.fill(
                      child: _Block(
                        title: 'Sem programação',
                        subtitle: null,
                        focused: rowFocused,
                        onAir: false,
                        onTap: () => onTap(null),
                      ),
                    ),
                  for (final p in programmes)
                    Positioned(
                      left: math.max(0.0, x(p.start, start)) - scrollX,
                      width:
                          x(p.stop, start) - math.max(0.0, x(p.start, start)),
                      top: 0,
                      bottom: 0,
                      child: _Block(
                        title: p.title,
                        subtitle: '${hhmm(p.start)}–${hhmm(p.stop)}',
                        focused: identical(focused, p),
                        onAir: !p.start.isAfter(now) && now.isBefore(p.stop),
                        onTap: () => onTap(p),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({
    required this.title,
    required this.subtitle,
    required this.focused,
    required this.onAir,
    required this.onTap,
  });
  final String title;
  final String? subtitle;
  final bool focused;
  final bool onAir;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.all(2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: focused
            ? Brand.accent
            : onAir
            ? Brand.surface
            : Brand.surface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: focused ? Colors.black : null,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: TextStyle(
                fontSize: 12,
                color: focused ? Colors.black87 : Brand.textSecondary,
              ),
            ),
        ],
      ),
    ),
  );
}

class _ProgrammeDialog extends StatelessWidget {
  const _ProgrammeDialog({required this.channel, required this.programme});
  final Channel channel;
  final Programme? programme;

  @override
  Widget build(BuildContext context) {
    final p = programme;
    return AlertDialog(
      title: Text(p?.title ?? channel.name),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              p == null
                  ? channel.name
                  : '${channel.name} · ${hhmm(p.start)}–${hhmm(p.stop)}',
              style: const TextStyle(color: Brand.textSecondary),
            ),
            if (p?.description case final d?) ...[
              const SizedBox(height: 12),
              Text(d, maxLines: 8, overflow: TextOverflow.ellipsis),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Fechar'),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Assistir canal'),
        ),
      ],
    );
  }
}
