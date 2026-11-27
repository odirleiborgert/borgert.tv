import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';

import '../../app/channel_providers.dart';
import '../../app/epg_provider.dart';
import '../../app/providers.dart';
import '../../core/channel.dart';
import '../../core/channel_prefs.dart';
import '../../widgets/focusable_tile.dart';
import '../epg/epg_settings_dialog.dart';
import '../epg/now_next.dart';
import '../epg/schedule_panel.dart';
import '../player/player_keys.dart';
import '../player/player_screen.dart';
import 'channel_number_overlay.dart';
import 'channel_search_screen.dart';
import 'channel_logo.dart';

const kAllGroups = 'Todos';
const kFavoritesGroup = '★ Favoritos';
const kRecentsGroup = 'Recentes';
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
  Timer? _tick;
  late final _number = NumberEntryController(onNumber: _openNumber)
    ..addListener(() {
      if (mounted) setState(() {});
    });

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
    _number.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  void _open(List<Channel> visible, int index) async {
    // Número na tela + Enter/OK (ou clique): vale o número digitado.
    if (_number.active) {
      _number.confirm();
      return;
    }
    await ref.read(playChannelsProvider)(context, visible, index);
    // Ao voltar do player, o último canal pode ter mudado.
    final storage = await ref.read(storageProvider.future);
    final last = await storage.loadLastChannelUrl();
    if (mounted) setState(() => _lastUrl = last);
  }

  /// Número digitado: abre o canal na lista completa ou avisa.
  void _openNumber(int n) {
    final all = ref.read(playlistProvider).value?.channels ?? const <Channel>[];
    final c = channelByNumber(all, n);
    if (c == null) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text('Canal $n não existe')));
      return;
    }
    _open(all, all.indexOf(c));
  }

  void _toggleFavorite(Channel? c) {
    if (c != null) ref.read(channelFavoritesProvider.notifier).toggle(c);
  }

  void _openSearch() {
    _number.cancel();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ChannelSearchScreen()),
    );
  }

  /// Canal que tem o foco agora (null se o foco está nas categorias,
  /// na lupa ou nos botões).
  Channel? _focusedChannel() {
    final slot = FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<_ChannelSlot>();
    if (slot == null || slot.index >= _visible.length) return null;
    return _visible[slot.index];
  }

  List<Channel> _visible = const [];

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    if (ctrl && key == LogicalKeyboardKey.keyF) {
      _openSearch();
      return KeyEventResult.handled;
    }
    if (ctrl) return KeyEventResult.ignored;
    final focused = _focusedChannel();
    if (key == LogicalKeyboardKey.keyG && focused != null) {
      _number.cancel();
      showSchedule(context, focused);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyS ||
        key == LogicalKeyboardKey.contextMenu) {
      _toggleFavorite(focused);
      return KeyEventResult.handled;
    }
    final d = digitOf(key);
    if (d != null) {
      _number.add(d);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final playlist = ref.watch(playlistProvider).value;
    final channels = playlist?.channels ?? const <Channel>[];
    final favorites = ref.watch(favoriteChannelsProvider).value ?? const [];
    final recents = ref.watch(recentChannelListProvider).value ?? const [];
    final favKeys = ref.watch(channelFavoritesProvider).value;
    if (!_ready) return const Scaffold();

    final groups = [
      if (favorites.isNotEmpty) kFavoritesGroup,
      if (recents.isNotEmpty) kRecentsGroup,
      ...groupsOf(channels),
    ];
    // Categoria que esvaziou (ex.: último favorito desmarcado) volta a Todos.
    if (!groups.contains(_group)) _group = kAllGroups;
    final group = _group;
    final visible = switch (group) {
      kAllGroups => channels,
      kFavoritesGroup => favorites,
      kRecentsGroup => recents,
      _ => channels.where((c) => c.group == group).toList(),
    };
    _visible = visible;
    var focusIndex = visible.indexWhere((c) => c.url == _lastUrl);
    if (focusIndex < 0) focusIndex = 0;
    _scroll ??= ScrollController(
      initialScrollOffset: (focusIndex - 3).clamp(0, 1 << 30) * _rowExtent,
    );

    return Scaffold(
      body: Focus(
        onKeyEvent: _onKey,
        child: Stack(
          children: [
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
                    child: Row(
                      children: [
                        const Spacer(),
                        IconButton(
                          tooltip: 'Buscar canais',
                          onPressed: _openSearch,
                          icon: const Icon(Icons.search),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            _number.cancel();
                            showEpgSettingsDialog(context);
                          },
                          icon: const Icon(Icons.event_note),
                          label: const Text('Guia'),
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
                                    selected: g == group,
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
                                    key: ValueKey(group),
                                    controller: group == kAllGroups
                                        ? _scroll
                                        : null,
                                    padding: const EdgeInsets.all(12),
                                    itemExtent: _rowExtent,
                                    itemCount: visible.length,
                                    itemBuilder: (context, i) {
                                      final c = visible[i];
                                      final fav =
                                          favKeys?.contains(channelKey(c)) ??
                                          false;
                                      return _ChannelSlot(
                                        index: i,
                                        child: GestureDetector(
                                          onLongPress: () => _toggleFavorite(c),
                                          child: FocusableTile(
                                            autofocus: i == focusIndex,
                                            onSelect: () => _open(visible, i),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                  ),
                                              child: Row(
                                                children: [
                                                  SizedBox(
                                                    width: 48,
                                                    child: Text(
                                                      '${c.number}',
                                                      style: const TextStyle(
                                                        color:
                                                            Brand.textSecondary,
                                                      ),
                                                    ),
                                                  ),
                                                  ChannelLogo(channel: c),
                                                  const SizedBox(width: 14),
                                                  Expanded(
                                                    child: Column(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Row(
                                                          children: [
                                                            Flexible(
                                                              child: Text(
                                                                c.name,
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                              ),
                                                            ),
                                                            if (fav) ...[
                                                              const SizedBox(
                                                                width: 6,
                                                              ),
                                                              const Text(
                                                                '★',
                                                                style: TextStyle(
                                                                  color: Brand
                                                                      .accent,
                                                                ),
                                                              ),
                                                            ],
                                                          ],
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
            if (_number.active)
              Positioned(
                top: 24,
                right: 32,
                child: ChannelNumberOverlay(digits: _number.digits),
              ),
          ],
        ),
      ),
    );
  }
}

/// Marca a linha do canal (índice na lista visível) para achar o canal
/// com foco na hora da tecla — a lista muda e o foco fica na mesma posição.
class _ChannelSlot extends StatelessWidget {
  const _ChannelSlot({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
