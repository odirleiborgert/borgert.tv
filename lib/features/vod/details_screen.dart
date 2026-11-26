import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/vod_providers.dart';
import '../../core/vod/tmdb.dart';
import '../../core/vod/vod_catalog.dart';
import '../../widgets/back_on_esc.dart';
import '../../widgets/focusable_tile.dart';
import '../player/playable.dart';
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
    return _DetailsScaffold(
      name: movie.name,
      year: movie.year,
      logo: movie.logo,
      info: info,
      crewLabel: 'Direção',
      versions: movie.sources.length,
      onPlay: () async {
        final src = await chooseSource(context, ref, movie.key, movie.sources);
        if (src == null || !context.mounted) return;
        await ref.read(playVodProvider)(
          context,
          Playable(title: info?.title ?? movie.name, source: src),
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

  Future<void> _play(VodEpisode ep, String title) async {
    final src = await chooseSource(context, ref, widget.series.key, ep.sources);
    if (src == null || !mounted) return;
    await ref.read(playVodProvider)(
      context,
      Playable(
        title: title,
        subtitle: 'T${ep.season} · E${ep.episode.toString().padLeft(2, '0')}',
        source: src,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.series;
    final info = ref.watch(seriesInfoProvider(s.key)).value;
    final episodes = s.seasons[_season] ?? const <VodEpisode>[];
    final epInfo =
        ref.watch(seasonInfoProvider((s.key, _season))).value ?? const {};
    final first = s.seasons.values.first.first;

    return _DetailsScaffold(
      name: s.name,
      year: s.year,
      logo: s.logo,
      info: info,
      crewLabel: 'Criação',
      versions: 1,
      onPlay: () => _play(first, info?.title ?? s.name),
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
                  onSelect: () => _play(ep, info?.title ?? s.name),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'E${ep.episode.toString().padLeft(2, '0')} · '
                          '${epInfo[ep.episode]?.name ?? 'Episódio ${ep.episode}'}',
                        ),
                        if (epInfo[ep.episode]?.overview != null)
                          Text(
                            epInfo[ep.episode]!.overview!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 12,
                            ),
                          ),
                      ],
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

class _DetailsScaffold extends StatelessWidget {
  const _DetailsScaffold({
    required this.name,
    required this.year,
    required this.logo,
    required this.info,
    required this.crewLabel,
    required this.versions,
    required this.onPlay,
    this.extra = const [],
  });

  final String name;
  final int? year;
  final String? logo;
  final TmdbInfo? info;
  final String crewLabel;
  final int versions;
  final VoidCallback onPlay;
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
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(meta, style: dim),
                            const SizedBox(height: 16),
                            if (i?.overview != null) Text(i!.overview!),
                            const SizedBox(height: 12),
                            if (i != null && i.cast.isNotEmpty)
                              Text('Elenco: ${i.cast.join(', ')}', style: dim),
                            if (i != null && i.crew.isNotEmpty)
                              Text(
                                '$crewLabel: ${i.crew.join(', ')}',
                                style: dim,
                              ),
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                FilledButton.icon(
                                  autofocus: true,
                                  onPressed: onPlay,
                                  icon: const Icon(Icons.play_arrow),
                                  label: const Text('Assistir'),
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
    );
  }
}
