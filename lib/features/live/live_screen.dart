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

/// Linha compacta: cabem ~8 canais numa TV 960x540 (lógico).
const _rowExtent = 56.0;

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
  const LiveScreen({super.key, this.upTarget});

  /// Para onde ↑ sai do topo das categorias ou da lista (um botão da barra).
  final FocusNode? upTarget;

  @override
  ConsumerState<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends ConsumerState<LiveScreen> {
  String _group = kAllGroups;
  String? _lastUrl;
  bool _ready = false;
  ScrollController? _scroll;
  Timer? _tick;

  /// Zona da lista de canais: as teclas chegam aqui enquanto um canal tem foco.
  final _listNode = FocusNode(
    debugLabel: 'canais-lista',
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// Um foco estável por categoria (para voltar a ela vindo da lista).
  final _catNodes = <String, FocusNode>{};
  FocusNode _catNode(String g) =>
      _catNodes.putIfAbsent(g, () => FocusNode(debugLabel: 'cat-$g'));

  static final _backKeys = {
    LogicalKeyboardKey.escape,
    LogicalKeyboardKey.goBack,
    LogicalKeyboardKey.browserBack,
  };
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
    _listNode.dispose();
    for (final n in _catNodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  bool _inList(FocusNode? n) => n != null && n.ancestors.contains(_listNode);
  bool _inCategories(FocusNode? n) => n != null && _catNodes.containsValue(n);

  /// Entra na lista de canais pelo primeiro item visível.
  void _enterList() {
    void focusFirst() =>
        _listNode.traversalDescendants.firstOrNull?.requestFocus();
    // Vindo de → a lista já está montada; foca na hora.
    focusFirst();
    // Vindo de OK a categoria acabou de refiltrar: tenta de novo após o frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_inList(FocusManager.instance.primaryFocus)) focusFirst();
    });
  }

  /// Volta para a categoria aberta.
  void _toCategories() => _catNode(_group).requestFocus();

  void _toUpTarget() => widget.upTarget?.requestFocus();

  /// Faixa de categorias: ← → trocam de categoria; ↓ (ou OK) entra na
  /// lista; ↑ sobe para a barra.
  KeyEventResult _onCategoryKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown) {
      _enterList();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      _toUpTarget();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft ||
        k == LogicalKeyboardKey.arrowRight) {
      // Nas pontas da faixa o foco não escapa para a lista.
      final before = FocusManager.instance.primaryFocus;
      before?.focusInDirection(
        k == LogicalKeyboardKey.arrowLeft
            ? TraversalDirection.left
            : TraversalDirection.right,
      );
      scheduleMicrotask(() {
        if (mounted && !_inCategories(FocusManager.instance.primaryFocus)) {
          before?.requestFocus();
        }
      });
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Lista: ← (ou Voltar) volta para a categoria; → não escapa para a
  /// prévia; ↑ no topo sobe para as categorias; ↓ segue rolando a lista.
  KeyEventResult _onListKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (_backKeys.contains(k) || k == LogicalKeyboardKey.arrowLeft) {
      _toCategories();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight) {
      // Nada interativo à direita (só a prévia): não deixa o foco se perder.
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      final before = FocusManager.instance.primaryFocus;
      // Primeiro canal: vai direto à categoria aberta (subir "pela seta"
      // cairia na categoria mais próxima e trocaria a lista).
      final slot = before?.context
          ?.findAncestorWidgetOfExactType<_ChannelSlot>();
      if (slot != null && slot.index == 0) {
        _toCategories();
        return KeyEventResult.handled;
      }
      final moved = before?.focusInDirection(TraversalDirection.up) ?? false;
      scheduleMicrotask(() {
        if (!mounted) return;
        if (!moved || !_inList(FocusManager.instance.primaryFocus)) {
          _toCategories();
        }
      });
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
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

    final list = Focus(
      focusNode: _listNode,
      onKeyEvent: _onListKey,
      child: FocusTraversalGroup(
        child: visible.isEmpty
            ? const Center(child: Text('Nenhum canal nesta categoria'))
            : ListView.builder(
                key: ValueKey(group),
                controller: group == kAllGroups ? _scroll : null,
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 16),
                itemExtent: _rowExtent,
                itemCount: visible.length,
                itemBuilder: (context, i) {
                  final c = visible[i];
                  final fav = favKeys?.contains(channelKey(c)) ?? false;
                  return _ChannelSlot(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: GestureDetector(
                        onLongPress: () => _toggleFavorite(c),
                        child: FocusableTile(
                          autofocus: i == focusIndex,
                          focusScale: 1.02,
                          onFocused: () {
                            if (_focusedPreview != c) {
                              setState(() => _focusedPreview = c);
                            }
                          },
                          onSelect: () => _open(visible, i),
                          child: _ChannelRow(channel: c, favorite: fav),
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );

    return Scaffold(
      body: Focus(
        onKeyEvent: _onKey,
        child: Stack(
          children: [
            SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Categorias numa faixa: a tela fica para a lista e a prévia.
                  SizedBox(
                    height: 52,
                    child: Focus(
                      canRequestFocus: false,
                      skipTraversal: true,
                      onKeyEvent: _onCategoryKey,
                      child: FocusTraversalGroup(
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                          children: [
                            for (final g in groups)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: FocusableTile(
                                  focusNode: _catNode(g),
                                  selected: g == group,
                                  focusScale: 1.05,
                                  radius: BorderRadius.circular(20),
                                  // A lista e a prévia acompanham o foco.
                                  onFocused: () {
                                    if (_group != g) {
                                      setState(() => _group = g);
                                    }
                                  },
                                  // OK entra na lista (como ↓).
                                  onSelect: () {
                                    setState(() => _group = g);
                                    _enterList();
                                  },
                                  child: _GroupChip(
                                    name: g,
                                    count: countOf(g),
                                    selected: g == group,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 4, child: list),
                              Expanded(
                                flex: 5,
                                // Altura limitada: a prévia se ajusta à
                                // tela em vez de cortar o pé.
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    4,
                                    24,
                                    12,
                                  ),
                                  child: LivePreview(
                                    channel: previewChannel,
                                    paused: _opening,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : list,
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

/// Categoria na faixa, com a contagem; a escolhida fica destacada.
class _GroupChip extends StatelessWidget {
  const _GroupChip({
    required this.name,
    required this.count,
    required this.selected,
  });
  final String name;
  final int count;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: selected
          ? Brand.accent.withValues(alpha: 0.22)
          : Colors.white.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected || name == kFavoritesGroup ? Brand.accent : null,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '$count',
          style: const TextStyle(color: Brand.textDisabled, fontSize: 12),
        ),
      ],
    ),
  );
}

/// Linha compacta do canal: número, logo, nome, ★ e o programa de agora
/// (a barra de progresso fica na prévia).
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
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              '${c.number}',
              style: const TextStyle(
                color: Brand.textSecondary,
                fontSize: 13,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          ChannelLogo(channel: c, size: 34),
          const SizedBox(width: 12),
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
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (favorite) ...[
                      const SizedBox(width: 6),
                      const Text('★', style: TextStyle(color: Brand.accent)),
                    ],
                  ],
                ),
                if (current != null)
                  Text(
                    current.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Brand.textSecondary,
                      fontSize: 12,
                    ),
                  ),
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
