import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/vod_providers.dart';
import '../../core/vod/tmdb.dart';
import '../../core/vod/vod_catalog.dart';
import '../../widgets/focusable_tile.dart';

const kPosterWidth = 140.0;
const kPosterHeight = 210.0;

/// Capa de filme ou série. Pede os dados ao TMDB só quando aparece na tela.
class PosterCard extends ConsumerWidget {
  const PosterCard.movie({
    super.key,
    required VodMovie this.movie,
    required this.onSelect,
    this.autofocus = false,
    this.progress,
    this.caption,
    this.onRemove,
  }) : series = null;
  const PosterCard.series({
    super.key,
    required VodSeries this.series,
    required this.onSelect,
    this.autofocus = false,
    this.progress,
    this.caption,
    this.onRemove,
  }) : movie = null;

  final VodMovie? movie;
  final VodSeries? series;
  final VoidCallback onSelect;
  final bool autofocus;

  /// Barra de progresso (Continuar assistindo), 0–1.
  final double? progress;

  /// Texto embaixo do nome no lugar do ano (ex.: "T1 · E03").
  final String? caption;

  /// Delete/Backspace/menu ou clique longo.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = movie, sr = series;
    final name = m != null ? m.name : sr!.name;
    final year = m != null ? m.year : sr!.year;
    final logo = m != null ? m.logo : sr!.logo;
    final TmdbInfo? info = movie != null
        ? ref.watch(movieInfoProvider(movie!.key)).value
        : ref.watch(seriesInfoProvider(series!.key)).value;
    final image = info?.posterUrl ?? logo;
    final shownYear = year ?? info?.year;

    Widget card = SizedBox(
      width: kPosterWidth,
      child: FocusableTile(
        autofocus: autofocus,
        onSelect: onSelect,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: kPosterWidth - 8,
                      height: kPosterHeight - 12,
                      child: image == null
                          ? NamePoster(name: name)
                          : Image.network(
                              image,
                              fit: BoxFit.cover,
                              cacheWidth: 300,
                              errorBuilder: (_, _, _) => NamePoster(name: name),
                            ),
                    ),
                  ),
                  if (progress != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        color: Brand.accent,
                        backgroundColor: Colors.black54,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(
                caption ?? shownYear?.toString() ?? '',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
    final remove = onRemove;
    if (remove != null) {
      void run() => remove();
      card = GestureDetector(
        onLongPress: run,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.delete): run,
            const SingleActivator(LogicalKeyboardKey.backspace): run,
            const SingleActivator(LogicalKeyboardKey.contextMenu): run,
          },
          child: card,
        ),
      );
    }
    return card;
  }
}

/// Capa gerada com o nome (sem imagem).
class NamePoster extends StatelessWidget {
  const NamePoster({super.key, required this.name});
  final String name;

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.center,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Brand.accent.withValues(alpha: 0.45), Brand.surface],
      ),
    ),
    child: Text(
      name,
      textAlign: TextAlign.center,
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    ),
  );
}

/// Grade de capas (busca, "Ver todos").
class PosterGrid extends StatelessWidget {
  const PosterGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => GridView.builder(
    padding: const EdgeInsets.all(20),
    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: kPosterWidth + 10,
      mainAxisExtent: kPosterHeight + 48,
    ),
    itemCount: children.length,
    itemBuilder: (_, i) => children[i],
  );
}
