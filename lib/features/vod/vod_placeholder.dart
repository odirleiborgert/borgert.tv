import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/storage.dart';
import '../onboarding/welcome_screen.dart';

enum VodSection { movies, series }

/// Até a Etapa 2: mostra o estado da lista de filmes e séries.
class VodPlaceholder extends ConsumerWidget {
  const VodPlaceholder({super.key, required this.section});
  final VodSection section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vod = ref.watch(vodPlaylistProvider).value;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            section == VodSection.movies
                ? Icons.movie_outlined
                : Icons.tv_outlined,
            size: 48,
            color: Colors.white38,
          ),
          const SizedBox(height: 12),
          if (vod == null) ...[
            const Text('Adicione uma lista de filmes e séries'),
            const SizedBox(height: 16),
            FilledButton(
              autofocus: true,
              onPressed: () => openAddPlaylist(context, PlaylistKind.vod),
              child: const Text('Adicionar lista de filmes e séries'),
            ),
          ] else
            Focus(
              autofocus: true,
              child: Text(
                '${vod.channels.length} títulos na lista — o acervo chega na próxima etapa',
              ),
            ),
        ],
      ),
    );
  }
}
