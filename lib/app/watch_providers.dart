import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/vod/favorites.dart';
import '../core/vod/vod_catalog.dart';
import '../core/vod/watch_history.dart';
import 'providers.dart';
import 'vod_providers.dart';

/// Onde a pessoa parou em cada filme/episódio.
final watchHistoryProvider =
    AsyncNotifierProvider<WatchHistoryNotifier, WatchHistory>(
      WatchHistoryNotifier.new,
    );

class WatchHistoryNotifier extends AsyncNotifier<WatchHistory> {
  Timer? _saveTimer;

  @override
  Future<WatchHistory> build() async {
    ref.onDispose(() => _saveTimer?.cancel());
    return (await ref.read(storageProvider.future)).loadWatchHistory();
  }

  WatchHistory get _current => state.value ?? WatchHistory.empty;

  /// Registra a posição; o disco é gravado no máximo a cada 2 s.
  void record({
    required String key,
    required Duration position,
    required Duration duration,
    required String url,
    String? seriesKey,
  }) {
    state = AsyncData(
      _current.record(
        WatchEntry(
          key: key,
          position: position,
          duration: duration,
          updatedAt: DateTime.now(),
          url: url,
          seriesKey: seriesKey,
        ),
      ),
    );
    _saveTimer ??= Timer(const Duration(seconds: 2), flush);
  }

  /// Tira do Continuar assistindo (volta se assistir de novo).
  void dismiss(String key) {
    // Vale até o último registro, mesmo com relógio adiantado/atrasado.
    final h = _current;
    var at = DateTime.now();
    for (final e in h.entries.values) {
      if ((e.key == key || e.seriesKey == key) && e.updatedAt.isAfter(at)) {
        at = e.updatedAt;
      }
    }
    state = AsyncData(h.dismiss(key, at));
    _saveTimer ??= Timer(const Duration(seconds: 2), flush);
  }

  /// Grava agora.
  Future<void> flush() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    final h = state.value;
    if (h == null) return;
    await (await ref.read(storageProvider.future)).saveWatchHistory(h);
  }

  /// "Limpar histórico".
  Future<void> clear() async {
    state = const AsyncData(WatchHistory.empty);
    await flush();
  }
}

final favoritesProvider = AsyncNotifierProvider<FavoritesNotifier, Favorites>(
  FavoritesNotifier.new,
);

class FavoritesNotifier extends AsyncNotifier<Favorites> {
  @override
  Future<Favorites> build() async =>
      (await ref.read(storageProvider.future)).loadFavorites();

  Future<void> toggle(String key) async {
    final next = (state.value ?? await future).toggle(key);
    state = AsyncData(next);
    await (await ref.read(storageProvider.future)).saveFavorites(next);
  }
}

final continueMoviesProvider = FutureProvider<List<ContinueMovie>>((ref) async {
  final c = await ref.watch(vodCatalogProvider.future);
  final h = await ref.watch(watchHistoryProvider.future);
  return c == null ? const [] : continueMovies(c, h);
});

final continueSeriesProvider = FutureProvider<List<ContinueSeries>>((
  ref,
) async {
  final c = await ref.watch(vodCatalogProvider.future);
  final h = await ref.watch(watchHistoryProvider.future);
  return c == null ? const [] : continueSeries(c, h);
});

final favoriteMoviesProvider = FutureProvider<List<VodMovie>>((ref) async {
  final c = await ref.watch(vodCatalogProvider.future);
  final f = await ref.watch(favoritesProvider.future);
  if (c == null) return const [];
  return [for (final k in f.keys) ?c.movieByKey(k)];
});

final favoriteSeriesProvider = FutureProvider<List<VodSeries>>((ref) async {
  final c = await ref.watch(vodCatalogProvider.future);
  final f = await ref.watch(favoritesProvider.future);
  if (c == null) return const [];
  return [for (final k in f.keys) ?c.seriesByKey(k)];
});
