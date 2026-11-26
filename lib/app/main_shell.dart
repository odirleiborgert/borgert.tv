import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/storage.dart';
import '../features/lists/lists_screen.dart';
import '../features/live/live_screen.dart';
import '../features/onboarding/welcome_screen.dart';
import '../features/vod/vod_browse_screen.dart';
import '../widgets/focusable_tile.dart';
import 'brand.dart';
import 'providers.dart';

const kTabs = ['Ao vivo', 'Filmes', 'Séries', 'Listas'];

/// Barra de abas no topo + conteúdo da aba.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  late int _tab = widget.initialTab;

  Widget _content() {
    switch (_tab) {
      case 0:
        final channels = ref.watch(playlistProvider).value;
        if (channels == null) return const _NoChannels();
        return LiveScreen(key: ValueKey(channels.updatedAt));
      case 1:
        return const VodBrowseScreen(section: VodSection.movies);
      case 2:
        return const VodBrowseScreen(section: VodSection.series);
      default:
        return const ListsScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            FocusTraversalGroup(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                child: Row(
                  children: [
                    const BrandLogo(),
                    const SizedBox(width: 24),
                    for (var i = 0; i < kTabs.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: FocusableTile(
                          selected: i == _tab,
                          onSelect: () => setState(() => _tab = i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            child: Text(
                              kTabs[i],
                              style: TextStyle(
                                fontWeight: i == _tab
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color: i == _tab
                                    ? Colors.white
                                    : Colors.white70,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: FocusTraversalGroup(
                child: KeyedSubtree(key: ValueKey(_tab), child: _content()),
              ),
            ),
          ],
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
        const Icon(Icons.live_tv, size: 48, color: Colors.white38),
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
