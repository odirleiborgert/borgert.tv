import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/storage.dart';
import '../features/parental/pin_dialog.dart';
import '../features/epg/epg_settings_dialog.dart';
import '../features/home/home_screen.dart';
import '../features/lists/lists_screen.dart';
import '../features/live/channel_search_screen.dart';
import '../features/live/live_screen.dart';
import '../features/onboarding/welcome_screen.dart';
import '../features/vod/search_screen.dart';
import '../features/vod/explore_screen.dart';
import '../features/vod/vod_browse_screen.dart';
import '../widgets/focusable_tile.dart';
import '../core/profiles.dart';
import '../features/profiles/profile_avatar.dart';
import 'brand.dart';
import 'open_players.dart';
import 'parental_providers.dart';
import 'profile_providers.dart';
import 'providers.dart';
import 'shell_providers.dart';
import 'ui_scale.dart';

const kTabs = ['Início', 'Ao vivo', 'Filmes', 'Séries', 'Ajustes'];

const _exitWindow = Duration(seconds: 2);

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

  /// Perfil infantil (com 2+ perfis): sem a aba Ajustes.
  bool get _kids {
    final many = (ref.watch(profilesProvider).value?.profiles.length ?? 1) > 1;
    return many && ref.watch(activeProfileIsKidsProvider);
  }

  List<String> get _tabs => _kids ? kTabs.sublist(0, 4) : kTabs;

  Future<void> _switchProfile() async {
    if (_kids &&
        !await confirmParentalPin(context, ref, title: 'Trocar perfil')) {
      return;
    }
    ref.read(activeProfileProvider.notifier).signOut();
  }

  Widget _content() {
    // Aba que sumiu (perfil infantil) volta para o Início.
    if (_tab >= _tabs.length) _tab = 0;
    switch (_tab) {
      case 0:
        return const HomeScreen();
      case 1:
        final channels = ref.watch(playlistProvider).value;
        if (channels == null) return const _NoChannels();
        return LiveScreen(key: ValueKey(channels.updatedAt));
      case 2:
        return const VodBrowseScreen(section: VodSection.movies);
      case 3:
        return const VodBrowseScreen(section: VodSection.series);
      default:
        return const ListsScreen();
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

  /// Ligado pelo primeiro voltar no Início; apaga sozinho depois de 2 s.
  Timer? _exitArmed;

  @override
  void dispose() {
    _exitArmed?.cancel();
    super.dispose();
  }

  /// Voltar do controle com a barra de abas na tela: fora do Início vai para
  /// o Início; no Início pede um segundo voltar (em 2 s) antes de sair.
  void _onBack() {
    if (_tab != 0) {
      _select(0);
      return;
    }
    if (_exitArmed?.isActive ?? false) {
      _exitArmed!.cancel();
      exitApp();
      return;
    }
    _exitArmed = Timer(_exitWindow, () {});
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Aperte voltar de novo para sair'),
          duration: _exitWindow,
        ),
      );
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
                                          for (var i = 0; i < _tabs.length; i++)
                                            _TabLabel(
                                              text: _tabs[i],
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
                                onSelect: () => showEpgSettingsDialog(context),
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
