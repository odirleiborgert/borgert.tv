import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/ui_scale.dart';
import '../../app/watch_providers.dart';
import '../../core/vod/vod_catalog.dart';
import '../../core/vod/watch_history.dart';
import '../player/playable.dart';
import 'play.dart';
import 'poster_card.dart';
import 'vod_browse_screen.dart';

/// Fileira com título e capas roláveis de lado.
class PosterRow extends StatelessWidget {
  const PosterRow({
    super.key,
    required this.title,
    required this.children,
    this.wide = false,
    this.height,
  });
  final String title;

  /// Altura da faixa de cartões (padrão: capas ou cartões 16:9).
  final double? height;
  final List<Widget> children;

  /// Cartões 16:9 (Continuar assistindo).
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final scale = UiScale.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(scale(40), scale(14), scale(40), 0),
          child: Text(
            title,
            style: TextStyle(fontSize: scale(19), fontWeight: FontWeight.w800),
          ),
        ),
        SizedBox(
          height: height ?? posterRowHeight(context, wide: wide),
          child: FocusTraversalGroup(
            child: ListView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: EdgeInsets.symmetric(horizontal: scale(34)),
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}

/// Cartão largo do Continuar assistindo: toca do ponto, e remove (com
/// confirmação) pelo Delete/menu.
Widget continueCard(BuildContext context, WidgetRef ref, ContinueItem item) =>
    switch (item) {
      ContinueMovie(:final movie, :final entry) => PosterCard.movie(
        wide: true,
        key: ValueKey('c:${movie.key}'),
        movie: movie,
        progress: entry.fraction,
        onSelect: () => _resumeMovie(context, ref, item),
        onRemove: () => _confirmRemove(context, ref, movie.key),
      ),
      ContinueSeries(:final series, :final episode, :final resume) =>
        PosterCard.series(
          wide: true,
          key: ValueKey('c:${series.key}'),
          series: series,
          progress: resume?.fraction,
          caption: episodeLabel(episode),
          onSelect: () => _resumeSeries(context, ref, item),
          onRemove: () => _confirmRemove(context, ref, series.key),
        ),
    };

/// Capa de favorito (filme ou série): abre a ficha.
Widget favoriteCard(BuildContext context, Object item) => switch (item) {
  VodMovie m => PosterCard.movie(
    key: ValueKey('f:${m.key}'),
    movie: m,
    onSelect: () => openMovie(context, m),
  ),
  VodSeries s => PosterCard.series(
    key: ValueKey('f:${s.key}'),
    series: s,
    onSelect: () => openSeries(context, s),
  ),
  _ => throw ArgumentError(item),
};

Future<void> _confirmRemove(
  BuildContext context,
  WidgetRef ref,
  String key,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Remover de Continuar assistindo?'),
      content: const Text('O progresso fica guardado.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Remover'),
        ),
      ],
    ),
  );
  if (ok == true) ref.read(watchHistoryProvider.notifier).dismiss(key);
}

Future<void> _resumeMovie(
  BuildContext context,
  WidgetRef ref,
  ContinueMovie item,
) async {
  final c = ProviderScope.containerOf(context);
  final src = await preferredSource(c, item.movie.key, item.movie.sources);
  if (!context.mounted) return;
  await ref.read(playVodProvider)(
    context,
    moviePlayable(item.movie, src, startAt: item.entry.position),
  );
}

Future<void> _resumeSeries(
  BuildContext context,
  WidgetRef ref,
  ContinueSeries item,
) async {
  final c = ProviderScope.containerOf(context);
  final src = await preferredSource(c, item.series.key, item.episode.sources);
  if (!context.mounted) return;
  await ref.read(playVodProvider)(
    context,
    episodePlayable(
      c,
      item.series,
      item.episode,
      src,
      startAt: item.resume?.position ?? Duration.zero,
    ),
  );
}
