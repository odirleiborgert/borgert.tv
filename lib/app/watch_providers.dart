import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/storage.dart';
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

  /// Armazenamento do perfil de onde este histórico veio.
  late Storage _storage;

  /// Último estado ainda não gravado (lido no descarte, onde `state` não vale).
  WatchHistory? _unsaved;

  @override
  Future<WatchHistory> build() async {
    ref.onDispose(() {
      // Trocou de perfil com gravação pendente: grava no perfil antigo.
      if (_saveTimer != null) {
        _saveTimer!.cancel();
        _saveTimer = null;
        final h = _unsaved;
        if (h != null) _storage.saveWatchHistory(h).catchError((Object _) {});
      }
    });
    _storage = await ref.watch(storageProvider.future);
    return _storage.loadWatchHistory();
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
    _unsaved = state.value;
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
    _unsaved = state.value;
    _saveTimer ??= Timer(const Duration(seconds: 2), flush);
  }

  /// Grava agora.
  Future<void> flush() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    final h = state.value;
    _unsaved = null;
    if (h == null) return;
    await future.then((_) {}, onError: (Object _) {});
    await _storage.saveWatchHistory(h);
  }

  /// "Limpar histórico".
  Future<void> clear() async {
    // Ainda carregando: espera, senão a carga traria o histórico de volta.
    await future.then((_) {}, onError: (Object _) {});
    state = const AsyncData(WatchHistory.empty);
    await flush();
  }
}

final favoritesProvider = AsyncNotifierProvider<FavoritesNotifier, Favorites>(
  FavoritesNotifier.new,
);

class FavoritesNotifier extends AsyncNotifier<Favorites> {
  late Storage _storage;

  @override
  Future<Favorites> build() async {
    _storage = await ref.watch(storageProvider.future);
    return _storage.loadFavorites();
  }

  Future<void> toggle(String key) async {
    final next = (state.value ?? await future).toggle(key);
    state = AsyncData(next);
    await _storage.saveFavorites(next);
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
