import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/vod_providers.dart';
import '../../app/watch_providers.dart';
import '../../core/vod/tmdb.dart';
import '../../core/vod/vod_catalog.dart';
import '../../core/vod/watch_history.dart';
import '../../widgets/back_on_esc.dart';
import '../../widgets/focusable_tile.dart';
import '../player/playable.dart';
import '../player/vod_controls.dart';
import 'play.dart';
import 'poster_card.dart';

String formatRuntime(int minutes) => minutes >= 60
    ? '${minutes ~/ 60}h${(minutes % 60).toString().padLeft(2, '0')}'
    : '$minutes min';

String formatRating(double r) =>
    '★ ${r.toStringAsFixed(1).replaceAll('.', ',')}';

/// Uma versão: devolve direto. Várias: pergunta, com a preferida em primeiro,
/// e lembra a escolha para o título.
Future<VodSource?> chooseSource(
  BuildContext context,
  WidgetRef ref,
  String titleKey,
  List<VodSource> sources,
) async {
  if (sources.length == 1) return sources.single;
  final prefs = await ref.read(preferredVersionProvider.future);
  final ordered = orderSources(sources, prefs[titleKey]);
  if (!context.mounted) return null;
  final picked = await showDialog<VodSource>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Escolha a versão'),
      children: [
        for (var i = 0; i < ordered.length; i++)
          SimpleDialogOption(
            child: FocusableTile(
              autofocus: i == 0,
              onSelect: () => Navigator.pop(ctx, ordered[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Text(ordered[i].label),
              ),
            ),
          ),
      ],
    ),
  );
  if (picked != null) {
    await ref
        .read(preferredVersionProvider.notifier)
        .choose(titleKey, picked.label);
  }
  return picked;
}

class MovieDetailsScreen extends ConsumerWidget {
  const MovieDetailsScreen({super.key, required this.movie});
  final VodMovie movie;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(movieInfoProvider(movie.key)).value;
    final entry = ref.watch(watchHistoryProvider).value?[movie.key];
    final resume =
        entry != null && !entry.watched && entry.position >= kMinProgress
        ? entry
        : null;
    final favorite =
        ref.watch(favoritesProvider).value?.contains(movie.key) ?? false;
    final title = info?.title ?? movie.name;

    return _DetailsScaffold(
      name: movie.name,
      year: movie.year,
      logo: movie.logo,
      info: info,
      crewLabel: 'Direção',
      versions: movie.sources.length,
      favorite: favorite,
      onToggleFavorite: () =>
          ref.read(favoritesProvider.notifier).toggle(movie.key),
      resumeLabel: resume == null
          ? null
          : 'Continuar ${formatDuration(resume.position)}',
      onResume: resume == null
          ? null
          : () async {
              final src = await preferredSource(
                ProviderScope.containerOf(context),
                movie.key,
                movie.sources,
              );
              if (!context.mounted) return;
              await ref.read(playVodProvider)(
                context,
                moviePlayable(
                  movie,
                  src,
                  title: title,
                  startAt: resume.position,
                ),
              );
            },
      onPlay: () async {
        final src = await chooseSource(context, ref, movie.key, movie.sources);
        if (src == null || !context.mounted) return;
        await ref.read(playVodProvider)(
          context,
          moviePlayable(movie, src, title: title),
        );
      },
    );
  }
}

class SeriesDetailsScreen extends ConsumerStatefulWidget {
  const SeriesDetailsScreen({super.key, required this.series});
  final VodSeries series;

  @override
  ConsumerState<SeriesDetailsScreen> createState() =>
      _SeriesDetailsScreenState();
}

class _SeriesDetailsScreenState extends ConsumerState<SeriesDetailsScreen> {
  late int _season = widget.series.seasons.keys.first;

  /// Toca o episódio; em andamento, continua de onde parou.
  Future<void> _play(
    VodEpisode ep,
    String title, {
    Duration? startAt,
    bool ask = true,
  }) async {
    final c = ProviderScope.containerOf(context);
    final s = widget.series;
    final src = ask
        ? await chooseSource(context, ref, s.key, ep.sources)
        : await preferredSource(c, s.key, ep.sources);
    if (src == null || !mounted) return;
    final entry = ref.read(watchHistoryProvider).value?[ep.key];
    final from =
        startAt ??
        (entry != null && !entry.watched && entry.position >= kMinProgress
            ? entry.position
            : Duration.zero);
    await ref.read(playVodProvider)(
      context,
      episodePlayable(c, s, ep, src, title: title, startAt: from),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.series;
    final info = ref.watch(seriesInfoProvider(s.key)).value;
    final history = ref.watch(watchHistoryProvider).value ?? WatchHistory.empty;
    final favorite =
        ref.watch(favoritesProvider).value?.contains(s.key) ?? false;
    final episodes = s.seasons[_season] ?? const <VodEpisode>[];
    final epInfo =
        ref.watch(seasonInfoProvider((s.key, _season))).value ?? const {};
    final first = s.seasons.values.first.first;
    final title = info?.title ?? s.name;
    final target = seriesTarget(s, history);
    final resume = target?.resume;
    final resumePos = resume != null && resume.position >= kMinProgress
        ? resume.position
        : null;

    return _DetailsScaffold(
      name: s.name,
      year: s.year,
      logo: s.logo,
      info: info,
      crewLabel: 'Criação',
      versions: 1,
      favorite: favorite,
      onToggleFavorite: () =>
          ref.read(favoritesProvider.notifier).toggle(s.key),
      resumeLabel: target == null
          ? null
          : 'Continuar ${episodeLabel(target.episode)}'
                '${resumePos == null ? '' : ' · ${formatDuration(resumePos)}'}',
      onResume: target == null
          ? null
          : () => _play(
              target.episode,
              title,
              startAt: resumePos ?? Duration.zero,
              ask: false,
            ),
      onPlay: () => _play(first, title, startAt: Duration.zero),
      extra: [
        const SizedBox(height: 24),
        FocusTraversalGroup(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final n in s.seasons.keys)
                FocusableTile(
                  selected: n == _season,
                  onSelect: () => setState(() => _season = n),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Text('Temporada $n'),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FocusTraversalGroup(
          child: Column(
            children: [
              for (final ep in episodes)
                FocusableTile(
                  onSelect: () => _play(ep, title),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: _EpisodeRow(
                      ep: ep,
                      name: epInfo[ep.episode]?.name,
                      overview: epInfo[ep.episode]?.overview,
                      entry: history[ep.key],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Linha do episódio: ✓ visto, barra em andamento.
class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow({
    required this.ep,
    required this.name,
    required this.overview,
    required this.entry,
  });
  final VodEpisode ep;
  final String? name;
  final String? overview;
  final WatchEntry? entry;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final watched = e?.watched ?? false;
    final inProgress = e != null && !watched && e.position >= kMinProgress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'E${ep.episode.toString().padLeft(2, '0')} · '
                '${name ?? 'Episódio ${ep.episode}'}',
              ),
            ),
            if (watched)
              const Text(
                '✓',
                style: TextStyle(color: Brand.accent, fontSize: 18),
              ),
          ],
        ),
        if (overview != null)
          Text(
            overview!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
        if (inProgress)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SizedBox(
              width: 200,
              child: LinearProgressIndicator(
                value: e.fraction,
                minHeight: 3,
                color: Brand.accent,
                backgroundColor: Colors.white24,
              ),
            ),
          ),
      ],
    );
  }
}

class _DetailsScaffold extends StatelessWidget {
  const _DetailsScaffold({
    required this.name,
    required this.year,
    required this.logo,
    required this.info,
    required this.crewLabel,
    required this.versions,
    required this.onPlay,
    required this.favorite,
    required this.onToggleFavorite,
    this.resumeLabel,
    this.onResume,
    this.extra = const [],
  });

  final String name;
  final int? year;
  final String? logo;
  final TmdbInfo? info;
  final String crewLabel;
  final int versions;
  final VoidCallback onPlay;
  final bool favorite;
  final VoidCallback onToggleFavorite;

  /// "Continuar 5:12" / "Continuar T1 · E03"; null = sem progresso.
  final String? resumeLabel;
  final VoidCallback? onResume;
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) {
    final i = info;
    final meta = [
      if ((year ?? i?.year) != null) '${year ?? i!.year}',
      if (i != null && i.genres.isNotEmpty) i.genres.join(', '),
      if (i?.rating != null && i!.rating! > 0) formatRating(i.rating!),
      if (i?.runtime != null) formatRuntime(i!.runtime!),
      if (versions > 1) '$versions versões',
    ].join('  ·  ');
    final poster = i?.posterUrl ?? logo;
    const dim = TextStyle(color: Colors.white70);

    return BackOnEsc(
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyS): onToggleFavorite,
        },
        child: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (i?.backdropUrl != null)
                Opacity(
                  opacity: 0.25,
                  child: Image.network(
                    i!.backdropUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox(),
                  ),
                ),
              SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(32),
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 200,
                            height: 300,
                            child: poster == null
                                ? NamePoster(name: name)
                                : Image.network(
                                    poster,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) =>
                                        NamePoster(name: name),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 28),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                i?.title ?? name,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium,
                              ),
                              const SizedBox(height: 6),
                              Text(meta, style: dim),
                              const SizedBox(height: 16),
                              if (i?.overview != null) Text(i!.overview!),
                              const SizedBox(height: 12),
                              if (i != null && i.cast.isNotEmpty)
                                Text(
                                  'Elenco: ${i.cast.join(', ')}',
                                  style: dim,
                                ),
                              if (i != null && i.crew.isNotEmpty)
                                Text(
                                  '$crewLabel: ${i.crew.join(', ')}',
                                  style: dim,
                                ),
                              const SizedBox(height: 20),
                              Wrap(
                                spacing: 12,
                                runSpacing: 8,
                                children: [
                                  if (resumeLabel != null)
                                    FilledButton.icon(
                                      autofocus: true,
                                      onPressed: onResume,
                                      icon: const Icon(Icons.play_arrow),
                                      label: Text(resumeLabel!),
                                    ),
                                  (resumeLabel == null
                                      ? FilledButton.icon
                                      : OutlinedButton.icon)(
                                    autofocus: resumeLabel == null,
                                    onPressed: onPlay,
                                    icon: Icon(
                                      resumeLabel == null
                                          ? Icons.play_arrow
                                          : Icons.replay,
                                    ),
                                    label: Text(
                                      resumeLabel == null
                                          ? 'Assistir'
                                          : 'Assistir do início',
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: onToggleFavorite,
                                    icon: Icon(
                                      favorite
                                          ? Icons.favorite
                                          : Icons.favorite_border,
                                      color: favorite ? Brand.accent : null,
                                    ),
                                    label: Text(
                                      favorite ? 'Favorito' : 'Favoritar',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    ...extra,
                  ],
                ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: SafeArea(
                  child: ExcludeFocus(
                    child: IconButton(
                      tooltip: 'Voltar',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back, color: Brand.accent),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
