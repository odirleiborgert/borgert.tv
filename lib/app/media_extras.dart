import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/vod/online_subtitles.dart';
import '../core/vod/skip_segments.dart';
import '../core/vod/tmdb.dart';
import 'vod_providers.dart';

/// De qual título é o vídeo do player (para TMDB, pular abertura e legendas).
class VodMedia {
  const VodMedia.movie(this.titleKey) : season = null, episode = null;
  const VodMedia.episode(this.titleKey, int this.season, int this.episode);

  /// Chave do filme ou da série no catálogo.
  final String titleKey;
  final int? season;
  final int? episode;

  bool get isSeries => season != null;

  @override
  bool operator ==(Object other) =>
      other is VodMedia &&
      other.titleKey == titleKey &&
      other.season == season &&
      other.episode == episode;

  @override
  int get hashCode => Object.hash(titleKey, season, episode);
}

final introDbClientProvider = Provider<IntroDbClient>(
  (ref) => IntroDbClient(http.Client()),
);

final onlineSubtitlesClientProvider = Provider<OnlineSubtitlesClient>(
  (ref) => OnlineSubtitlesClient(http.Client()),
);

/// Dados do TMDB do título (do cache sempre que possível).
final mediaTmdbProvider = FutureProvider.autoDispose
    .family<TmdbInfo?, VodMedia>((ref, m) async {
      final catalog = await ref.watch(vodCatalogProvider.future);
      final repo = await ref.watch(tmdbRepositoryProvider.future);
      if (catalog == null) return null;
      if (m.isSeries) {
        final s = catalog.seriesByKey(m.titleKey);
        return s == null ? null : repo.series(s);
      }
      final movie = catalog.movieByKey(m.titleKey);
      return movie == null ? null : repo.movie(movie);
    });

/// Abertura, resumo e créditos do vídeo; vazio sem dados.
final skipSegmentsProvider = FutureProvider.autoDispose
    .family<List<SkipSegment>, VodMedia>((ref, m) async {
      final info = await ref.watch(mediaTmdbProvider(m).future);
      if (info == null) return const [];
      return ref
          .read(introDbClientProvider)
          .fetch(info.id, season: m.season, episode: m.episode);
    });

/// Legendas da internet do vídeo; vazio sem dados.
final onlineSubtitlesProvider = FutureProvider.autoDispose
    .family<List<OnlineSubtitle>, VodMedia>((ref, m) async {
      final info = await ref.watch(mediaTmdbProvider(m).future);
      if (info == null) return const [];
      final repo = await ref.watch(tmdbRepositoryProvider.future);
      final imdb = await repo.imdbIdOf(info, series: m.isSeries);
      if (imdb == null) return const [];
      return ref
          .read(onlineSubtitlesClientProvider)
          .search(imdb, season: m.season, episode: m.episode);
    });
