import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/storage.dart';
import '../features/parental/pin_dialog.dart';
import '../features/epg/guide_grid_screen.dart';
import '../features/home/home_screen.dart';
import '../features/lists/lists_screen.dart';
import '../features/live/channel_search_screen.dart';
import '../features/live/live_screen.dart';
import '../features/onboarding/welcome_screen.dart';
import '../features/sports/sports_screen.dart';
import '../features/vod/search_screen.dart';
import '../features/vod/explore_screen.dart';
import '../features/vod/vod_browse_screen.dart';
import '../widgets/focusable_tile.dart';
import '../core/profiles.dart';
import '../features/profiles/profile_avatar.dart';
import 'brand.dart';
import 'parental_providers.dart';
import 'back_to_exit.dart';
import 'profile_providers.dart';
import 'playback_providers.dart';
import 'providers.dart';
import 'shell_providers.dart';
import 'ui_scale.dart';

/// Abas em texto; Ajustes ([kSettingsTab]) é a engrenagem à direita.
const kTabs = ['Início', 'Ao vivo', 'Filmes', 'Séries', 'Esportes'];
const kSportsTab = 4;
const kSettingsTab = 5;

/// Barra de abas no topo + conteúdo da aba.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  /// Perfil em uso, só quando há 2+ perfis (senão não há o que trocar).
  Profile? get _activeProfile {
    final list = ref.watch(profilesProvider).value;
    final id = ref.watch(activeProfileProvider);
    if (list == null || list.profiles.length < 2 || id == null) return null;
    return list.byId(id);
  }

  late int _tab = widget.initialTab;

  @override
  void initState() {
    super.initState();
    // Os players leem a decodificação na hora de abrir: já deixa carregado.
    ref.read(playbackPrefsProvider);
  }

  /// Perfil infantil (com 2+ perfis): sem Ajustes.
  bool get _kids {
    final many = (ref.watch(profilesProvider).value?.profiles.length ?? 1) > 1;
    return many && ref.watch(activeProfileIsKidsProvider);
  }

  /// Engrenagem dos Ajustes: ↑ do topo dos Ajustes volta para ela.
  final _settingsNode = FocusNode(debugLabel: 'engrenagem');

  /// Lupa do Ao vivo: ↑ do topo das categorias/lista sobe para ela.
  final _liveSearchNode = FocusNode(debugLabel: 'busca-canais');

  Future<void> _switchProfile() async {
    if (_kids &&
        !await confirmParentalPin(context, ref, title: 'Trocar perfil')) {
      return;
    }
    ref.read(activeProfileProvider.notifier).signOut();
  }

  Widget _content() {
    // Ajustes que sumiu (perfil infantil) volta para o Início.
    if (_tab == kSettingsTab && _kids) _tab = 0;
    switch (_tab) {
      case 0:
        return const HomeScreen();
      case 1:
        final channels = ref.watch(playlistProvider).value;
        if (channels == null) return const _NoChannels();
        return LiveScreen(
          key: ValueKey(channels.updatedAt),
          upTarget: _liveSearchNode,
        );
      case 2:
        return const VodBrowseScreen(section: VodSection.movies);
      case 3:
        return const VodBrowseScreen(section: VodSection.series);
      case kSportsTab:
        // Os jogos só aparecem com os canais da lista onde eles passam.
        if (ref.watch(playlistProvider).value == null) {
          return const _NoChannels();
        }
        return const SportsScreen();
      default:
        return ListsScreen(upTarget: _settingsNode);
    }
  }

  /// Início, Filmes e Séries: destaque no topo e lupa de filmes/séries.
  bool get _vodTab => _tab == 0 || _tab == 2 || _tab == 3;

  void _openSearch() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SearchScreen(
        section: switch (_tab) {
          2 => VodSection.movies,
          3 => VodSection.series,
          _ => null, // Início: os dois
        },
      ),
    ),
  );

  /// No Início, sair pede um segundo voltar.
  final _backToExit = BackToExit();

  @override
  void dispose() {
    _backToExit.dispose();
    _settingsNode.dispose();
    _liveSearchNode.dispose();
    super.dispose();
  }

  /// Voltar do controle com a barra de abas na tela: fora do Início vai para
  /// o Início; no Início pede um segundo voltar (em 2 s) antes de sair.
  void _onBack() {
    if (_tab != 0) {
      _select(0);
      return;
    }
    _backToExit.press(context);
  }

  void _select(int i) {
    if (i == _tab) return;
    ref.read(topBarSolidProvider.notifier).set(false);
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    final scale = UiScale.of(context);
    final barHeight = kTopBarHeight * scale.factor;
    // Início/Filmes/Séries: barra transparente sobre o destaque até rolar.
    final solid = !_vodTab || ref.watch(topBarSolidProvider);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              top: _vodTab ? 0 : barHeight + MediaQuery.paddingOf(context).top,
              child: FocusTraversalGroup(
                // A barra já ocupou o topo: o conteúdo não soma de novo a
                // barra de status (o destaque de Filmes/Séries vai por baixo).
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: !_vodTab,
                  child: KeyedSubtree(key: ValueKey(_tab), child: _content()),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: AnimatedContainer(
                duration: Brand.normal,
                decoration: BoxDecoration(
                  color: solid
                      ? Brand.background.withValues(alpha: 0.96)
                      : Colors.transparent,
                  gradient: solid
                      ? null
                      : const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xB30A0D12), Color(0x000A0D12)],
                        ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: SizedBox(
                    height: barHeight,
                    child: FocusTraversalGroup(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: scale.isPhone ? 8 : scale(32),
                        ),
                        child: Row(
                          children: [
                            // Logotipo e abas à esquerda; o que sobra empurra
                            // os botões (busca, guia, perfil) para a direita.
                            Expanded(
                              child: Row(
                                children: [
                                  // Logotipo só onde sobra espaço para as abas;
                                  // se apertar, ele encolhe (1 : 3), não as abas.
                                  if (!scale.isPhone &&
                                      MediaQuery.sizeOf(context).width >=
                                          900) ...[
                                    Flexible(child: BrandLogo(size: scale(22))),
                                    SizedBox(width: scale(20)),
                                  ],
                                  // No celular as abas rolam de lado.
                                  Flexible(
                                    flex: 3,
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: [
                                          for (var i = 0; i < kTabs.length; i++)
                                            _TabLabel(
                                              text: kTabs[i],
                                              active: i == _tab,
                                              onSelect: () => _select(i),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_tab == 1 &&
                                ref.watch(playlistProvider).value != null) ...[
                              FocusableTile(
                                focusNode: _liveSearchNode,
                                onSelect: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const ChannelSearchScreen(),
                                  ),
                                ),
                                child: Padding(
                                  padding: EdgeInsets.all(scale(8)),
                                  child: Tooltip(
                                    message: 'Buscar canais',
                                    child: Icon(Icons.search, size: scale(26)),
                                  ),
                                ),
                              ),
                              FocusableTile(
                                onSelect: () => openGuideGrid(context),
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: scale(10),
                                    vertical: scale(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.event_note, size: scale(22)),
                                      SizedBox(width: scale(6)),
                                      const Text('Guia'),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            if (_tab == 2 || _tab == 3)
                              FocusableTile(
                                onSelect: () => openExplore(
                                  context,
                                  _tab == 2
                                      ? VodSection.movies
                                      : VodSection.series,
                                ),
                                child: Padding(
                                  padding: EdgeInsets.all(scale(8)),
                                  child: Tooltip(
                                    message: 'Filtrar e ordenar',
                                    child: Icon(Icons.tune, size: scale(26)),
                                  ),
                                ),
                              ),
                            if (_vodTab)
                              FocusableTile(
                                onSelect: _openSearch,
                                child: Padding(
                                  padding: EdgeInsets.all(scale(8)),
                                  child: Tooltip(
                                    message: 'Buscar',
                                    child: Icon(Icons.search, size: scale(26)),
                                  ),
                                ),
                              ),
                            if (!_kids)
                              _SettingsButton(
                                focusNode: _settingsNode,
                                active: _tab == kSettingsTab,
                                onSelect: () => _select(kSettingsTab),
                              ),
                            if (_activeProfile case final p?)
                              FocusableTile(
                                onSelect: _switchProfile,
                                child: Padding(
                                  padding: EdgeInsets.all(scale(8)),
                                  child: Tooltip(
                                    message: 'Trocar perfil',
                                    child: ProfileAvatar(
                                      avatar: p.avatar,
                                      size: scale(30),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ajustes na barra: engrenagem; aberta, verde-água com o sublinhado das abas.
class _SettingsButton extends StatelessWidget {
  const _SettingsButton({
    required this.focusNode,
    required this.active,
    required this.onSelect,
  });
  final FocusNode focusNode;
  final bool active;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final scale = UiScale.of(context);
    return FocusableTile(
      focusNode: focusNode,
      onSelect: onSelect,
      child: Padding(
        padding: EdgeInsets.fromLTRB(scale(8), scale(8), scale(8), scale(3)),
        child: Tooltip(
          message: 'Ajustes',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                active ? Icons.settings : Icons.settings_outlined,
                size: scale(26),
                color: active ? Brand.accent : Brand.textPrimary,
              ),
              const SizedBox(height: 3),
              AnimatedContainer(
                duration: Brand.fast,
                height: 2,
                width: active ? scale(18) : 0,
                color: Brand.accent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Aba em texto: ativa em branco com sublinhado verde-água.
class _TabLabel extends StatelessWidget {
  const _TabLabel({
    required this.text,
    required this.active,
    required this.onSelect,
  });
  final String text;
  final bool active;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final scale = UiScale.of(context);
    return Padding(
      padding: EdgeInsets.only(right: scale(4)),
      child: FocusableTile(
        onSelect: onSelect,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: scale.isPhone ? 8 : scale(12),
            vertical: scale(6),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: TextStyle(
                  fontSize: scale(15),
                  fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                  color: active ? Brand.textPrimary : Brand.textSecondary,
                ),
              ),
              const SizedBox(height: 3),
              AnimatedContainer(
                duration: Brand.fast,
                height: 2,
                width: active ? scale(18) : 0,
                color: Brand.accent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoChannels extends StatelessWidget {
  const _NoChannels();

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.live_tv, size: 48, color: Brand.textDisabled),
        const SizedBox(height: 12),
        const Text('Adicione uma lista de canais'),
        const SizedBox(height: 16),
        FilledButton(
          autofocus: true,
          onPressed: () => openAddPlaylist(context, PlaylistKind.channels),
          child: const Text('Adicionar lista de canais'),
        ),
      ],
    ),
  );
}
