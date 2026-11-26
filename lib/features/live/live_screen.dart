import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/epg_provider.dart';
import '../../app/providers.dart';
import '../../core/channel.dart';
import '../../widgets/focusable_tile.dart';
import '../epg/epg_settings_dialog.dart';
import '../epg/now_next.dart';
import '../epg/schedule_panel.dart';
import '../player/player_screen.dart';
import 'channel_logo.dart';

const kAllGroups = 'Todos';
const _rowExtent = 84.0;

/// "Todos" + grupos na ordem em que aparecem na lista.
List<String> groupsOf(List<Channel> channels) {
  final seen = <String>{};
  return [
    kAllGroups,
    for (final c in channels)
      if (seen.add(c.group)) c.group,
  ];
}

class LiveScreen extends ConsumerStatefulWidget {
  const LiveScreen({super.key});

  @override
  ConsumerState<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends ConsumerState<LiveScreen> {
  String _group = kAllGroups;
  String? _lastUrl;
  bool _ready = false;
  ScrollController? _scroll;
  Channel? _focused;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _loadLast();
    // Atualiza "agora/a seguir" e as barras de progresso.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      // App aberto por dias (TV Box): baixa o guia de novo quando vencer.
      ref.read(epgProvider.notifier).checkStale();
      setState(() {});
    });
  }

  Future<void> _loadLast() async {
    final storage = await ref.read(storageProvider.future);
    final last = await storage.loadLastChannelUrl();
    if (!mounted) return;
    setState(() {
      _lastUrl = last;
      _ready = true;
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _scroll?.dispose();
    super.dispose();
  }

  void _open(List<Channel> visible, int index) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(channels: visible, initialIndex: index),
      ),
    );
    // Ao voltar do player, o último canal pode ter mudado.
    final storage = await ref.read(storageProvider.future);
    final last = await storage.loadLastChannelUrl();
    if (mounted) setState(() => _lastUrl = last);
  }

  Future<void> _confirmRemove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Trocar de lista?'),
        content: const Text(
          'A lista atual sai deste aparelho e você vai adicionar outra.',
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Trocar'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(playlistProvider.notifier).remove();
  }

  @override
  Widget build(BuildContext context) {
    final playlist = ref.watch(playlistProvider).value;
    final channels = playlist?.channels ?? const <Channel>[];
    if (!_ready) return const Scaffold();

    final groups = groupsOf(channels);
    final visible = _group == kAllGroups
        ? channels
        : channels.where((c) => c.group == _group).toList();
    var focusIndex = visible.indexWhere((c) => c.url == _lastUrl);
    if (focusIndex < 0) focusIndex = 0;
    _scroll ??= ScrollController(
      initialScrollOffset: (focusIndex - 3).clamp(0, 1 << 30) * _rowExtent,
    );

    return Scaffold(
      body: Focus(
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.keyG &&
              _focused != null) {
            showSchedule(context, _focused!);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Row(
                  children: [
                    const BrandLogo(),
                    const SizedBox(width: 16),
                    Text(
                      'Ao vivo',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => showEpgSettingsDialog(context),
                      icon: const Icon(Icons.event_note),
                      label: const Text('Guia'),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: _confirmRemove,
                      icon: const Icon(Icons.playlist_remove),
                      label: const Text('Trocar lista'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 240,
                      child: FocusTraversalGroup(
                        child: ListView(
                          padding: const EdgeInsets.all(12),
                          children: [
                            for (final g in groups)
                              FocusableTile(
                                selected: g == _group,
                                onSelect: () => setState(() => _group = g),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    g,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: FocusTraversalGroup(
                        child: visible.isEmpty
                            ? const Center(
                                child: Text('Nenhum canal nesta categoria'),
                              )
                            : ListView.builder(
                                key: ValueKey(_group),
                                controller: _group == kAllGroups
                                    ? _scroll
                                    : null,
                                padding: const EdgeInsets.all(12),
                                itemExtent: _rowExtent,
                                itemCount: visible.length,
                                itemBuilder: (context, i) {
                                  final c = visible[i];
                                  return FocusableTile(
                                    autofocus: i == focusIndex,
                                    onFocused: () => _focused = c,
                                    onSelect: () => _open(visible, i),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 48,
                                            child: Text(
                                              '${c.number}',
                                              style: const TextStyle(
                                                color: Colors.white54,
                                              ),
                                            ),
                                          ),
                                          ChannelLogo(channel: c),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  c.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                NowNext(
                                                  channel: c,
                                                  compact: true,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
