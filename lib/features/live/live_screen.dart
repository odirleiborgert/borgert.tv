import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parental_providers.dart';
import '../../app/brand.dart';

import '../../app/channel_providers.dart';
import '../../app/epg_provider.dart';
import '../../app/providers.dart';
import '../../core/channel.dart';
import '../../core/channel_prefs.dart';
import '../../core/epg/epg_guide.dart';
import '../../core/vod/title_parser.dart';
import '../../app/ui_scale.dart';
import '../../widgets/focusable_tile.dart';
import '../epg/schedule_panel.dart';
import '../player/player_keys.dart';
import '../player/player_screen.dart';
import 'channel_number_overlay.dart';
import 'channel_search_screen.dart';
import 'channel_logo.dart';
import 'live_preview.dart';

const kAllGroups = 'Todos';
const kFavoritesGroup = '★ Favoritos';
const kRecentsGroup = 'Recentes';
const _rowExtent = 84.0;

/// Todos, Recentes e Favoritos (quando houver) no topo; as categorias da
/// lista depois, de A a Z.
List<String> groupsOf(
  List<Channel> channels, {
  bool favorites = false,
  bool recents = false,
}) {
  final names = {for (final c in channels) c.group}.toList()
    ..sort(compareNames);
  return [
    kAllGroups,
    if (recents) kRecentsGroup,
    if (favorites) kFavoritesGroup,
    ...names,
  ];
}

/// Canais de A a Z (sem acento nem caixa; "Premiere 2" antes de "Premiere 10").
List<Channel> sortByName(Iterable<Channel> channels) =>
    channels.toList()..sort((a, b) => compareNames(a.name, b.name));

final _chunks = RegExp(r'\d+|\D+');

/// Compara nomes como uma pessoa: ignora acento e caixa, e números contam
/// pelo valor.
int compareNames(String a, String b) {
  final x = _chunks.allMatches(normalizeKey(a)).map((m) => m[0]!).toList();
  final y = _chunks.allMatches(normalizeKey(b)).map((m) => m[0]!).toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    final nx = int.tryParse(x[i]);
    final ny = int.tryParse(y[i]);
    final c = nx != null && ny != null
        ? nx.compareTo(ny)
        : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  final c = x.length.compareTo(y.length);
  return c != 0 ? c : a.compareTo(b);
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
    // Para a prévia e espera o mpv soltar o canal antes do player abrir.
    setState(() => _opening = true);
    await ref.read(activePreviewProvider).stop();
    if (!mounted) return;
    await ref.read(playChannelsProvider)(context, visible, index);
    if (mounted) setState(() => _opening = false);
    // Ao voltar do player, o último canal pode ter mudado.
    final storage = await ref.read(storageProvider.future);
    final last = await storage.loadLastChannelUrl();
    if (mounted) setState(() => _lastUrl = last);
  }

  /// Número digitado: abre o canal na lista completa ou avisa.
  void _openNumber(int n) {
    // Busca, guia ou player por cima (abertos pela barra): ignora o número.
    if (!mounted || !(ModalRoute.isCurrentOf(context) ?? true)) return;
    final all = ref.read(channelsProvider).value ?? const <Channel>[];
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

  /// Abrindo o player: prévia pausada.
  bool _opening = false;

  /// Canal com foco na lista (para a prévia).
  Channel? _focusedPreview;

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
    final channels = ref.watch(channelsProvider).value ?? const <Channel>[];
    final favorites = ref.watch(favoriteChannelsProvider).value ?? const [];
    final recents = ref.watch(recentChannelListProvider).value ?? const [];
    final favKeys = ref.watch(channelFavoritesProvider).value;
    if (!_ready) return const Scaffold();

    // Categorias da lista com a contagem: Todos, Recentes e Favoritos no
    // topo, o resto de A a Z.
    final counts = <String, int>{};
    for (final c in channels) {
      counts[c.group] = (counts[c.group] ?? 0) + 1;
    }
    final groups = groupsOf(
      channels,
      favorites: favorites.isNotEmpty,
      recents: recents.isNotEmpty,
    );
    int countOf(String g) => switch (g) {
      kAllGroups => channels.length,
      kFavoritesGroup => favorites.length,
      kRecentsGroup => recents.length,
      _ => counts[g] ?? 0,
    };
    // Categoria que esvaziou (ex.: último favorito desmarcado) volta a Todos.
    if (!groups.contains(_group)) _group = kAllGroups;
    final group = _group;
    final visible = switch (group) {
      kAllGroups => channels,
      kFavoritesGroup => favorites,
      kRecentsGroup => recents,
      // Dentro da categoria, de A a Z (Todos segue a numeração da lista).
      _ => sortByName(channels.where((c) => c.group == group)),
    };
    _visible = visible;
    var focusIndex = visible.indexWhere((c) => c.url == _lastUrl);
    if (focusIndex < 0) focusIndex = 0;
    _scroll ??= ScrollController(
      initialScrollOffset: (focusIndex - 3).clamp(0, 1 << 30) * _rowExtent,
    );

    // Prévia: o canal focado, se está na lista; senão o que ganharia o foco.
    final focused = _focusedPreview;
    final previewChannel = focused != null && visible.contains(focused)
        ? focused
        : (visible.isEmpty ? null : visible[focusIndex]);
    final wide =
        MediaQuery.sizeOf(context).width >= 900 && !UiScale.of(context).isPhone;

    return Scaffold(
      body: Focus(
        onKeyEvent: _onKey,
        child: Stack(
          children: [
            SafeArea(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 230,
                    child: FocusTraversalGroup(
                      child: ListView(
                        padding: const EdgeInsets.all(12),
                        children: [
                          for (final g in groups)
                            FocusableTile(
                              selected: g == group,
                              onSelect: () => setState(() => _group = g),
                              child: _GroupRow(
                                name: g,
                                count: countOf(g),
                                selected: g == group,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 5,
                    child: FocusTraversalGroup(
                      child: visible.isEmpty
                          ? const Center(
                              child: Text('Nenhum canal nesta categoria'),
                            )
                          : ListView.builder(
                              key: ValueKey(group),
                              controller: group == kAllGroups ? _scroll : null,
                              padding: const EdgeInsets.all(12),
                              itemExtent: _rowExtent,
                              itemCount: visible.length,
                              itemBuilder: (context, i) {
                                final c = visible[i];
                                final fav =
                                    favKeys?.contains(channelKey(c)) ?? false;
                                return _ChannelSlot(
                                  index: i,
                                  child: GestureDetector(
                                    onLongPress: () => _toggleFavorite(c),
                                    child: FocusableTile(
                                      autofocus: i == focusIndex,
                                      onFocused: () {
                                        if (_focusedPreview != c) {
                                          setState(() => _focusedPreview = c);
                                        }
                                      },
                                      onSelect: () => _open(visible, i),
                                      child: _ChannelRow(
                                        channel: c,
                                        favorite: fav,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ),
                  if (wide)
                    Expanded(
                      flex: 4,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(12, 12, 28, 12),
                        child: LivePreview(
                          channel: previewChannel,
                          paused: _opening,
                        ),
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

/// Categoria com a contagem; a escolhida ganha a barrinha verde-água.
class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.name,
    required this.count,
    required this.selected,
  });
  final String name;
  final int count;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(
          color: selected ? Brand.accent : Colors.transparent,
          width: 3,
        ),
      ),
    ),
    padding: const EdgeInsets.fromLTRB(11, 12, 12, 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: name == kFavoritesGroup
                ? const TextStyle(color: Brand.accent)
                : null,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$count',
          style: const TextStyle(color: Brand.textDisabled, fontSize: 12),
        ),
      ],
    ),
  );
}

/// Linha do canal: número, logo, nome, ★ e o programa de agora.
class _ChannelRow extends ConsumerWidget {
  const _ChannelRow({required this.channel, required this.favorite});
  final Channel channel;
  final bool favorite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = channel;
    final guide = ref.watch(epgProvider).value;
    final now = ref.watch(clockProvider)();
    final current = guide?.nowFor(c.url, now);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: Text(
              '${c.number}',
              style: const TextStyle(color: Brand.textSecondary),
            ),
          ),
          ChannelLogo(channel: c),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (favorite) ...[
                      const SizedBox(width: 6),
                      const Text('★', style: TextStyle(color: Brand.accent)),
                    ],
                  ],
                ),
                if (current != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    current.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Brand.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: 180,
                    child: LinearProgressIndicator(
                      value: progressOf(current, now),
                      minHeight: 3,
                      color: Brand.accent,
                      backgroundColor: Colors.white12,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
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
