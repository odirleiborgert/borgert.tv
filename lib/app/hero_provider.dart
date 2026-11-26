import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/vod/tmdb.dart';
import '../core/vod/vod_catalog.dart';
import '../features/vod/vod_browse_screen.dart';
import 'vod_providers.dart';

/// Sorteio (substituível nos testes).
final randomProvider = Provider<Random>((ref) => Random());

/// Título do destaque grande.
class HeroPick {
  const HeroPick({this.movie, this.series, this.info});
  final VodMovie? movie;
  final VodSeries? series;
  final TmdbInfo? info;

  String get key => movie?.key ?? series!.key;
  String get name => movie?.name ?? series!.name;
}

const _maxLookups = 10;

/// Sorteado uma vez por abertura do app: prefere quem já tem fundo no cache;
/// senão consulta até 10 títulos; senão o primeiro sorteado sem imagem.
final heroProvider = FutureProvider.family<HeroPick?, VodSection>((
  ref,
  section,
) async {
  final catalog = await ref.watch(vodCatalogProvider.future);
  if (catalog == null) return null;
  final repo = await ref.watch(tmdbRepositoryProvider.future);
  await repo.ready();
  final rnd = ref.read(randomProvider);

  if (section == VodSection.movies) {
    if (catalog.movies.isEmpty) return null;
    final order = [...catalog.movies]..shuffle(rnd);
    for (final m in order) {
      final i = repo.cachedMovie(m);
      if (i?.backdropPath != null) return HeroPick(movie: m, info: i);
    }
    for (final m in order.take(_maxLookups)) {
      final i = await repo.movie(m);
      if (i?.backdropPath != null) return HeroPick(movie: m, info: i);
    }
    return HeroPick(movie: order.first, info: repo.cachedMovie(order.first));
  }

  if (catalog.series.isEmpty) return null;
  final order = [...catalog.series]..shuffle(rnd);
  for (final s in order) {
    final i = repo.cachedSeries(s);
    if (i?.backdropPath != null) return HeroPick(series: s, info: i);
  }
  for (final s in order.take(_maxLookups)) {
    final i = await repo.series(s);
    if (i?.backdropPath != null) return HeroPick(series: s, info: i);
  }
  return HeroPick(series: order.first, info: repo.cachedSeries(order.first));
});
