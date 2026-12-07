import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/open_external.dart';
import '../../app/providers.dart';
import '../../app/ui_scale.dart';
import '../../core/channel.dart';
import '../../core/shows/show_link.dart';
import '../../core/storage.dart';
import '../../core/vod/vod_catalog.dart';
import '../../widgets/focus_first.dart';
import '../../widgets/focusable_tile.dart';
import '../../widgets/shimmer.dart';
import '../onboarding/welcome_screen.dart';
import '../player/playable.dart';
import '../vod/poster_card.dart';
import '../vod/vod_rows.dart';
import 'youtube_player_screen.dart';

/// Um item da lista de shows.
class ShowItem {
  ShowItem(this.entry) : link = ShowLink.parse(entry.url);
  final Channel entry;
  final ShowLink link;

  String get name => entry.name;

  /// Capa: a da lista (tvg-logo), senão a miniatura do YouTube.
  String? get image => entry.logo ?? link.thumbnail;
}

/// Fileiras da aba: uma por group-title, na ordem em que aparecem na lista.
List<(String, List<ShowItem>)> groupShows(List<Channel> entries) {
  final groups = <String, List<ShowItem>>{};
  for (final e in entries) {
    groups.putIfAbsent(e.group, () => []).add(ShowItem(e));
  }
  return [for (final g in groups.entries) (g.key, g.value)];
}

/// Link direto: toca no player do app, seguindo para os próximos links
/// diretos da mesma fileira.
Playable showPlayable(List<ShowItem> row, int index) {
  final item = row[index];
  final e = item.entry;
  final rest = row.skip(index + 1).toList();
  final nextIndex = rest.indexWhere((i) => !i.link.isYoutube);
  final next = nextIndex < 0 ? null : index + 1 + nextIndex;
  return Playable(
    title: item.name,
    subtitle: e.group,
    source: VodSource(
      url: e.url,
      label: 'Show',
      logo: e.logo,
      userAgent: e.userAgent,
      referrer: e.referrer,
    ),
    nextLabel: next == null ? null : row[next].name,
    next: next == null ? null : () async => showPlayable(row, next),
  );
}

/// Abre um show do YouTube. Android: no player embutido do YouTube, dentro
/// do app (vídeo que não aceita: no app do YouTube). Outros sistemas: fora
/// (navegador). Devolve false se não houve como abrir.
typedef PlayYoutube = Future<bool> Function(
  BuildContext context,
  ShowItem item,
);

final playYoutubeProvider = Provider<PlayYoutube>((ref) {
  final external = ref.read(openYoutubeProvider);
  return (context, item) async {
    final url = item.link.youtubeUrl;
    if (!Platform.isAndroid) return external(url);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => YoutubePlayerScreen(
          link: item.link,
          title: item.name,
          onUnplayable: () => external(url),
        ),
      ),
    );
    return true;
  };
});

/// Aba Shows: vídeos e playlists de uma lista M3U. YouTube toca no player
/// embutido do YouTube (Android) ou no navegador; links diretos, no player
/// do app.
class ShowsScreen extends ConsumerWidget {
  const ShowsScreen({super.key});

  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    List<ShowItem> row,
    int index,
  ) async {
    final item = row[index];
    if (!item.link.isYoutube) {
      await ref.read(playVodProvider)(context, showPlayable(row, index));
      return;
    }
    final ok = await ref.read(playYoutubeProvider)(context, item);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não encontrei o app do YouTube neste aparelho. '
            'Instale o YouTube para assistir aos shows.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(playlistsProvider(PlaylistKind.shows));
    final p = list.value;
    if (p == null) {
      return list.isLoading
          ? const Center(child: CircularProgressIndicator())
          : const NoShowsList();
    }
    final rows = groupShows(p.channels);
    final scale = UiScale.of(context);
    return FocusFirst(
      child: FocusTraversalGroup(
        child: ListView(
          padding: EdgeInsets.only(bottom: scale(24)),
          children: [
            for (final (title, items) in rows)
              PosterRow(
                key: ValueKey('row:$title'),
                title: title,
                wide: true,
                children: [
                  for (var i = 0; i < items.length; i++)
                    ShowCard(
                      key: ValueKey('show:$title:$i'),
                      item: items[i],
                      onSelect: () => _open(context, ref, items, i),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Cartão 16:9 de um show: capa, nome e um selo de playlist.
class ShowCard extends StatelessWidget {
  const ShowCard({super.key, required this.item, required this.onSelect});
  final ShowItem item;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final scale = UiScale.of(context);
    final w = kWideWidth * scale.factor;
    final h = kWideHeight * scale.factor;
    final radius = BorderRadius.circular(Brand.radius);
    final image = item.image;
    final fallback = NamePoster(name: item.name);
    final picture = image == null
        ? fallback
        : Image.network(
            image,
            fit: BoxFit.cover,
            cacheWidth: (w * 2).round(),
            loadingBuilder: (_, child, progress) => progress == null
                ? child
                : Shimmer(width: w, height: h, radius: radius),
            errorBuilder: (_, _, _) => fallback,
          );
    final caption = item.link.isPlaylist
        ? 'Playlist · YouTube'
        : item.link.isYoutube
        ? 'YouTube'
        : null;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: scale(6), vertical: 12),
      child: SizedBox(
        width: w,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FocusableTile(
              onSelect: onSelect,
              focusScale: 1.08,
              showBackground: false,
              radius: radius,
              child: ClipRRect(
                borderRadius: radius,
                child: SizedBox(
                  width: w,
                  height: h,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      picture,
                      if (item.link.isPlaylist)
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Icon(Icons.playlist_play, size: scale(18)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onSelect,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: scale(8)),
                  // Capa gerada com o nome: não repete embaixo.
                  if (image != null)
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: scale(14),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  Text(
                    caption ?? '',
                    maxLines: 1,
                    style: TextStyle(
                      color: Brand.textSecondary,
                      fontSize: scale(12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class NoShowsList extends StatelessWidget {
  const NoShowsList({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.music_video, size: 48, color: Brand.textDisabled),
          const SizedBox(height: 12),
          const Text('Adicione uma lista de shows'),
          const SizedBox(height: 6),
          const Text(
            'Uma lista M3U com links do YouTube (vídeos ou playlists) ou '
            'links diretos de vídeo. O group-title vira o nome da fileira.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Brand.textSecondary),
          ),
          const SizedBox(height: 16),
          FilledButton(
            autofocus: true,
            onPressed: () => openAddPlaylist(context, PlaylistKind.shows),
            child: const Text('Adicionar lista de shows'),
          ),
        ],
      ),
    ),
  );
}
