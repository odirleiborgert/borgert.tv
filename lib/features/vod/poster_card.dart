import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/vod_providers.dart';
import '../../app/ui_scale.dart';
import '../../core/vod/tmdb.dart';
import '../../core/vod/vod_catalog.dart';
import '../../widgets/focusable_tile.dart';
import '../../widgets/shimmer.dart';

const kPosterWidth = 150.0;
const kPosterHeight = 225.0;
const kWideWidth = 200.0;
const kWideHeight = 113.0;

/// Espaço do nome/legenda abaixo da imagem + folga para a capa crescer.
const _below = 52.0;
const _growRoom = 24.0;

/// Altura de uma fileira de capas (vertical) ou de cartões largos (16:9).
double posterRowHeight(BuildContext context, {bool wide = false}) {
  final f = UiScale.of(context).factor;
  return (wide ? kWideHeight : kPosterHeight) * f + _below * f + _growRoom;
}

/// Capa de filme ou série: vertical (grades) ou cartão largo 16:9 (fileiras,
/// no estilo das plataformas de streaming).
/// Pede os dados ao TMDB só quando aparece na tela.
class PosterCard extends ConsumerWidget {
  const PosterCard.movie({
    super.key,
    required VodMovie this.movie,
    required this.onSelect,
    this.autofocus = false,
    this.progress,
    this.caption,
    this.onRemove,
    this.wide = false,
  }) : series = null;
  const PosterCard.series({
    super.key,
    required VodSeries this.series,
    required this.onSelect,
    this.autofocus = false,
    this.progress,
    this.caption,
    this.onRemove,
    this.wide = false,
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

  /// Cartão 16:9 com a imagem de fundo (fileiras).
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scale = UiScale.of(context);
    final m = movie, sr = series;
    final name = m != null ? m.name : sr!.name;
    final year = m != null ? m.year : sr!.year;
    final logo = m != null ? m.logo : sr!.logo;
    final infoAsync = m != null
        ? ref.watch(movieInfoProvider(m.key))
        : ref.watch(seriesInfoProvider(sr!.key));
    final TmdbInfo? info = infoAsync.value;
    final image = wide
        ? (info?.backdropUrl ?? info?.posterUrl ?? logo)
        : (info?.posterUrl ?? logo);
    final shownYear = year ?? info?.year;
    final w = (wide ? kWideWidth : kPosterWidth) * scale.factor;
    final h = (wide ? kWideHeight : kPosterHeight) * scale.factor;
    final radius = BorderRadius.circular(Brand.radius);
    final namePoster = NamePoster(name: name);

    final Widget picture;
    // Capa gerada com o nome: embaixo fica só o ano/legenda (sem repetir).
    final namedCover = image == null && !infoAsync.isLoading;
    if (image != null) {
      picture = Image.network(
        image,
        fit: BoxFit.cover,
        cacheWidth: (w * 2).round(),
        loadingBuilder: (_, child, progress) => progress == null
            ? child
            : Shimmer(width: w, height: h, radius: radius),
        errorBuilder: (_, _, _) => namePoster,
      );
    } else if (infoAsync.isLoading) {
      picture = Shimmer(width: w, height: h, radius: radius);
    } else {
      picture = namePoster;
    }

    Widget card = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: scale(6),
        vertical: _growRoom / 2,
      ),
      child: SizedBox(
        width: w,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FocusableTile(
              autofocus: autofocus,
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
                ),
              ),
            ),
            // Toque no nome/legenda também abre (celular).
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onSelect,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: scale(8)),
                  if (!namedCover)
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: scale(14),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  Text(
                    caption ?? shownYear?.toString() ?? '',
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
    alignment: Alignment.bottomLeft,
    padding: const EdgeInsets.all(12),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Brand.surfaceHigh, Color(0xFF3A0A0D)],
      ),
    ),
    child: Text(
      name,
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w900,
        height: 1.1,
        letterSpacing: -0.3,
      ),
    ),
  );
}

/// Grade de capas (busca, "Ver todos").
class PosterGrid extends StatelessWidget {
  const PosterGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final f = UiScale.of(context).factor;
    return GridView.builder(
      padding: const EdgeInsets.all(20),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: kPosterWidth * f + 12 * f,
        mainAxisExtent: posterRowHeight(context),
      ),
      itemCount: children.length,
      itemBuilder: (_, i) => children[i],
    );
  }
}
