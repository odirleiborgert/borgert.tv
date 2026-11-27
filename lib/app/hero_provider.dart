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

/// Tempo máximo procurando um título com fundo (TMDB lento ou fora).
final heroBudgetProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 3500),
);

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
    final found = await _firstWithBackdrop(
      order.take(_maxLookups),
      repo.movie,
      ref.read(heroBudgetProvider),
    );
    if (found != null) return HeroPick(movie: found.$1, info: found.$2);
    return HeroPick(movie: order.first, info: repo.cachedMovie(order.first));
  }

  if (catalog.series.isEmpty) return null;
  final order = [...catalog.series]..shuffle(rnd);
  for (final s in order) {
    final i = repo.cachedSeries(s);
    if (i?.backdropPath != null) return HeroPick(series: s, info: i);
  }
  final found = await _firstWithBackdrop(
    order.take(_maxLookups),
    repo.series,
    ref.read(heroBudgetProvider),
  );
  if (found != null) return HeroPick(series: found.$1, info: found.$2);
  return HeroPick(series: order.first, info: repo.cachedSeries(order.first));
});

/// Primeiro (na ordem do sorteio) com fundo; consultas em paralelo e com
/// prazo total — quem não respondeu a tempo fica de fora.
Future<(T, TmdbInfo)?> _firstWithBackdrop<T>(
  Iterable<T> items,
  Future<TmdbInfo?> Function(T) lookup,
  Duration budget,
) async {
  final list = items.toList();
  final results = List<TmdbInfo?>.filled(list.length, null);
  await Future.wait<void>([
    for (var k = 0; k < list.length; k++)
      lookup(list[k]).then<void>((i) => results[k] = i, onError: (_) {}),
  ]).timeout(budget, onTimeout: () => const []);
  for (var k = 0; k < list.length; k++) {
    final i = results[k];
    if (i != null && i.backdropPath != null) return (list[k], i);
  }
  return null;
}

/// Destaques do Início: 3 filmes e 2 séries (o que faltar de um tipo vem do
/// outro), alternados filme/série. Sorteados uma vez por abertura do app.
final homeHeroProvider = FutureProvider<List<HeroPick>>((ref) async {
  final catalog = await ref.watch(vodCatalogProvider.future);
  if (catalog == null) return const [];
  final repo = await ref.watch(tmdbRepositoryProvider.future);
  await repo.ready();
  final rnd = ref.read(randomProvider);
  final budget = ref.read(heroBudgetProvider);

  const total = 5, wantSeries = 2;
  final nSeries = min(
    catalog.series.length,
    max(wantSeries, total - catalog.movies.length),
  );
  final nMovies = min(catalog.movies.length, total - nSeries);

  final pending = <Future<void>>[];
  late List<HeroPick> movies, series;
  pending.add(
    _pickMany(
      [...catalog.movies]..shuffle(rnd),
      nMovies,
      repo.cachedMovie,
      repo.movie,
      budget,
    ).then(
      (r) => movies = [for (final (m, i) in r) HeroPick(movie: m, info: i)],
    ),
  );
  pending.add(
    _pickMany(
      [...catalog.series]..shuffle(rnd),
      nSeries,
      repo.cachedSeries,
      repo.series,
      budget,
    ).then(
      (r) => series = [for (final (s, i) in r) HeroPick(series: s, info: i)],
    ),
  );
  await Future.wait(pending);

  // Alterna enquanto houver dos dois; o resto vai no fim.
  final out = <HeroPick>[];
  for (var k = 0; out.length < movies.length + series.length; k++) {
    if (k < movies.length) out.add(movies[k]);
    if (k < series.length) out.add(series[k]);
  }
  return out;
});

/// [n] títulos da ordem sorteada: primeiro quem já tem fundo no cache, depois
/// quem ganhou fundo numa consulta (até 10, com prazo), por fim sem imagem.
Future<List<(T, TmdbInfo?)>> _pickMany<T>(
  List<T> order,
  int n,
  TmdbInfo? Function(T) cached,
  Future<TmdbInfo?> Function(T) lookup,
  Duration budget,
) async {
  if (n <= 0) return const [];
  final out = <(T, TmdbInfo?)>[];
  final rest = <T>[];
  for (final x in order) {
    final i = cached(x);
    if (i?.backdropPath != null) {
      if (out.length < n) out.add((x, i));
    } else {
      rest.add(x);
    }
  }
  if (out.length >= n) return out;

  final ask = rest.take(_maxLookups).toList();
  final results = List<TmdbInfo?>.filled(ask.length, null);
  await Future.wait<void>([
    for (var k = 0; k < ask.length; k++)
      lookup(ask[k]).then<void>((i) => results[k] = i, onError: (_) {}),
  ]).timeout(budget, onTimeout: () => const []);
  final used = <T>{};
  for (var k = 0; k < ask.length && out.length < n; k++) {
    if (results[k]?.backdropPath != null) {
      out.add((ask[k], results[k]));
      used.add(ask[k]);
    }
  }
  for (final x in rest) {
    if (out.length >= n) break;
    if (!used.contains(x)) out.add((x, cached(x)));
  }
  return out;
}
