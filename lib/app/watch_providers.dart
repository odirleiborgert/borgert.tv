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

  /// Armazenamento do perfil cujo histórico está em `state` (null enquanto
  /// carrega: nesse intervalo `state` ainda pode ser de outro perfil).
  Storage? _storage;

  /// Mudança ainda não gravada e o armazenamento a que ela pertence —
  /// guardados juntos, para nunca gravar o histórico de um perfil no outro.
  WatchHistory? _unsaved;
  Storage? _unsavedTo;

  @override
  Future<WatchHistory> build() async {
    _storage = null;
    ref.onDispose(() {
      // Trocou de perfil com gravação pendente: grava no perfil de origem.
      _saveTimer?.cancel();
      _saveTimer = null;
      final h = _unsaved, to = _unsavedTo;
      _unsaved = null;
      _unsavedTo = null;
      if (h != null && to != null) {
        to.saveWatchHistory(h).catchError((Object _) {});
      }
    });
    final s = await ref.watch(storageProvider.future);
    final h = await s.loadWatchHistory();
    _storage = s;
    return h;
  }

  /// Histórico pronto do perfil atual; null enquanto carrega.
  WatchHistory? get _ready =>
      _storage == null || state.isLoading ? null : state.value;

  void _changed(WatchHistory h) {
    state = AsyncData(h);
    _unsaved = h;
    _unsavedTo = _storage;
    _saveTimer ??= Timer(const Duration(seconds: 2), flush);
  }

  /// Registra a posição; o disco é gravado no máximo a cada 2 s.
  void record({
    required String key,
    required Duration position,
    required Duration duration,
    required String url,
    String? seriesKey,
  }) {
    final h = _ready;
    if (h == null) return; // carregando (abrindo/trocando de perfil)
    _changed(
      h.record(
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
  }

  /// Tira do Continuar assistindo (volta se assistir de novo).
  void dismiss(String key) {
    final h = _ready;
    if (h == null) return;
    // Vale até o último registro, mesmo com relógio adiantado/atrasado.
    var at = DateTime.now();
    for (final e in h.entries.values) {
      if ((e.key == key || e.seriesKey == key) && e.updatedAt.isAfter(at)) {
        at = e.updatedAt;
      }
    }
    _changed(h.dismiss(key, at));
  }

  /// Grava agora o que está pendente, no perfil de onde veio.
  Future<void> flush() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    final h = _unsaved, to = _unsavedTo;
    _unsaved = null;
    _unsavedTo = null;
    if (h == null || to == null) return;
    await to.saveWatchHistory(h);
  }

  /// "Limpar histórico".
  Future<void> clear() async {
    // Ainda carregando: espera, senão a carga traria o histórico de volta.
    await future.then((_) {}, onError: (Object _) {});
    if (_storage == null) return;
    _changed(WatchHistory.empty);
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

/// Início: Continuar assistindo de filmes e séries juntos, mais recente 1º.
final continueAllProvider = FutureProvider<List<ContinueItem>>((ref) async {
  final m = await ref.watch(continueMoviesProvider.future);
  final s = await ref.watch(continueSeriesProvider.future);
  return <ContinueItem>[...m, ...s]
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
});

/// Início: filmes e séries favoritos ([VodMovie] ou [VodSeries]), na ordem
/// em que foram marcados (mais recente primeiro).
final favoriteVodProvider = FutureProvider<List<Object>>((ref) async {
  final c = await ref.watch(vodCatalogProvider.future);
  final f = await ref.watch(favoritesProvider.future);
  if (c == null) return const [];
  return [for (final k in f.keys) ?(c.movieByKey(k) ?? c.seriesByKey(k))];
});
