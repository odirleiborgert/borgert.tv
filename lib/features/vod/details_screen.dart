import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/theme.dart';
import '../../app/ui_scale.dart';
import '../../app/vod_providers.dart';
import '../../app/watch_providers.dart';
import '../../core/playlist_loader.dart';
import '../../core/vod/tmdb.dart';
import '../../core/vod/vod_catalog.dart';
import '../../core/vod/watch_history.dart';
import '../../widgets/back_on_esc.dart';
import '../../widgets/backdrop_image.dart';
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
    // Nome da lista: o do TMDB pode vir no idioma original.
    final title = movie.name;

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
          : () => playMovie(context, ref, movie, title: title),
      onPlay: () => playMovie(context, ref, movie, title: title, resume: false),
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
  int? _season;

  /// Série Xtream: buscando episódios / mensagem de erro.
  bool _fetching = false;
  String? _fetchError;

  @override
  void initState() {
    super.initState();
    if (widget.series.xtreamId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
    }
  }

  Future<void> _fetch() async {
    if (!mounted || _fetching) return;
    setState(() {
      _fetching = true;
      _fetchError = null;
    });
    try {
      await seriesWithEpisodes(
        ProviderScope.containerOf(context, listen: false),
        widget.series,
      );
    } on PlaylistLoadException catch (e) {
      if (mounted) setState(() => _fetchError = e.message);
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  /// Versão atual do catálogo (episódios do Xtream chegam depois).
  VodSeries get _current =>
      ref.watch(vodCatalogProvider).value?.seriesByKey(widget.series.key) ??
      widget.series;

  /// Toca o episódio; em andamento, continua de onde parou.
  Future<void> _play(
    VodEpisode ep,
    String title, {
    Duration? startAt,
    bool ask = true,
  }) async {
    final c = ProviderScope.containerOf(context);
    final s =
        ref.read(vodCatalogProvider).value?.seriesByKey(widget.series.key) ??
        widget.series;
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
    final s = _current;
    final season = _season ?? (s.seasons.isEmpty ? null : s.seasons.keys.first);
    final info = ref.watch(seriesInfoProvider(s.key)).value;
    final history = ref.watch(watchHistoryProvider).value ?? WatchHistory.empty;
    final favorite =
        ref.watch(favoritesProvider).value?.contains(s.key) ?? false;
    final episodes = s.seasons[season] ?? const <VodEpisode>[];
    final epInfo = season == null
        ? const <int, TmdbEpisodeInfo>{}
        : ref.watch(seasonInfoProvider((s.key, season))).value ?? const {};
    final title = s.name;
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
          : () => playSeries(context, ref, s, title: title),
      onPlay: () => playSeries(context, ref, s, title: title, resume: false),
      extra: [
        const SizedBox(height: 24),
        if (s.seasons.isEmpty && _fetching)
          const Row(
            children: [
              SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 12),
              Text('Carregando episódios…'),
            ],
          )
        else if (s.seasons.isEmpty && _fetchError != null)
          Row(
            children: [
              Flexible(child: Text(_fetchError!)),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: _fetch,
                child: const Text('Tentar de novo'),
              ),
            ],
          ),
        FocusTraversalGroup(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final n in s.seasons.keys)
                FocusableTile(
                  selected: n == season,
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
            style: const TextStyle(color: Brand.textSecondary, fontSize: 12),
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
    final scale = UiScale.of(context);
    final i = info;
    final meta = [
      if ((year ?? i?.year) != null) '${year ?? i!.year}',
      if (i != null && i.genres.isNotEmpty) i.genres.join(', '),
      if (i?.rating != null && i!.rating! > 0) formatRating(i.rating!),
      if (i?.runtime != null && i!.runtime! > 0) formatRuntime(i.runtime!),
      if (versions > 1) '$versions versões',
    ].join('  ·  ');
    final backdrop = scale.isTv ? i?.backdropUrlLarge : i?.backdropUrl;
    final poster = i?.posterUrl ?? logo;
    final dim = TextStyle(color: Brand.textSecondary, fontSize: scale(14));
    final size = MediaQuery.sizeOf(context);
    final textWidth = scale.isPhone ? double.infinity : size.width * 0.55;

    return BackOnEsc(
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyS): onToggleFavorite,
        },
        child: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              // Fundo em tela cheia, escurecido para o lado do texto.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: size.height * 0.75,
                child: BackdropImage(
                  url: backdrop,
                  leftFade: !scale.isPhone,
                  fallback: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [
                          Color(0x44E50914),
                          Color(0x22B20710),
                          Brand.background,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    scale.edge,
                    scale(48),
                    scale.edge,
                    scale(32),
                  ),
                  children: [
                    if (backdrop == null) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(Brand.radius),
                          child: SizedBox(
                            width: scale(140),
                            height: scale(210),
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
                      ),
                      SizedBox(height: scale(20)),
                    ] else
                      SizedBox(height: size.height * 0.22),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: textWidth),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: TextStyle(
                              fontSize: scale(scale.isPhone ? 30 : 42),
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1,
                              height: 1.05,
                            ),
                          ),
                          SizedBox(height: scale(8)),
                          Text(
                            meta,
                            style: dim.copyWith(fontWeight: FontWeight.w600),
                          ),
                          SizedBox(height: scale(16)),
                          if (i?.overview != null)
                            Text(
                              i!.overview!,
                              style: TextStyle(
                                fontSize: scale(15),
                                height: 1.4,
                              ),
                            ),
                          SizedBox(height: scale(12)),
                          if (i != null && i.cast.isNotEmpty)
                            Text('Elenco: ${i.cast.join(', ')}', style: dim),
                          if (i != null && i.crew.isNotEmpty)
                            Text(
                              '$crewLabel: ${i.crew.join(', ')}',
                              style: dim,
                            ),
                          SizedBox(height: scale(22)),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              if (resumeLabel != null)
                                FilledButton.icon(
                                  style: playButtonStyle,
                                  autofocus: true,
                                  onPressed: onResume,
                                  icon: const Icon(Icons.play_arrow),
                                  label: Text(resumeLabel!),
                                ),
                              (resumeLabel == null
                                  ? FilledButton.icon
                                  : OutlinedButton.icon)(
                                style: resumeLabel == null
                                    ? playButtonStyle
                                    : null,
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
                    ...extra,
                  ],
                ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: SafeArea(
                  // Focável: ↑ a partir dos botões chega aqui pelo controle.
                  child: IconButton(
                    tooltip: 'Voltar',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back),
                    style: ButtonStyle(
                      side: WidgetStateProperty.resolveWith(
                        (states) => states.contains(WidgetState.focused)
                            ? const BorderSide(color: Brand.accent, width: 2)
                            : null,
                      ),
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
