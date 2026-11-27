import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/storage.dart';
import '../core/vod/tmdb.dart';
import '../core/vod/vod_catalog.dart';
import 'providers.dart';

/// Chave do TMDB embutida no build (--dart-define-from-file=secrets.json).
final tmdbTokenProvider = Provider<String>(
  (ref) => const String.fromEnvironment('TMDB_TOKEN'),
);

final tmdbRepositoryProvider = FutureProvider<TmdbRepository>((ref) async {
  // Cache do TMDB é compartilhado: trocar de perfil não recarrega.
  final storage = await ref.read(storageProvider.future);
  final token = ref.watch(tmdbTokenProvider);
  final repo = TmdbRepository(
    token.isEmpty ? null : TmdbClient(http.Client(), token),
    storage,
  );
  ref.onDispose(repo.flush);
  return repo;
});

/// Filmes e séries da lista; null sem lista de filmes e séries.
final vodCatalogProvider = FutureProvider<VodCatalog?>((ref) async {
  final playlist = await ref.watch(vodPlaylistProvider.future);
  if (playlist == null) return null;
  return buildCatalogAsync(playlist.channels);
});

final movieInfoProvider = FutureProvider.autoDispose.family<TmdbInfo?, String>((
  ref,
  key,
) async {
  final movie = (await ref.watch(vodCatalogProvider.future))?.movieByKey(key);
  if (movie == null) return null;
  return (await ref.watch(tmdbRepositoryProvider.future)).movie(movie);
});

final seriesInfoProvider = FutureProvider.autoDispose.family<TmdbInfo?, String>(
  (ref, key) async {
    final series = (await ref.watch(vodCatalogProvider.future))
        ?.seriesByKey(key);
    if (series == null) return null;
    return (await ref.watch(tmdbRepositoryProvider.future)).series(series);
  },
);

/// (chave da série, temporada) → títulos e sinopses dos episódios.
final seasonInfoProvider = FutureProvider.autoDispose
    .family<Map<int, TmdbEpisodeInfo>, (String, int)>((ref, arg) async {
      final series = (await ref.watch(vodCatalogProvider.future))
          ?.seriesByKey(arg.$1);
      if (series == null) return const {};
      return (await ref.watch(tmdbRepositoryProvider.future))
          .season(series, arg.$2);
    });

/// Última versão escolhida por título (chave do filme/série → rótulo).
final preferredVersionProvider =
    AsyncNotifierProvider<PreferredVersionNotifier, Map<String, String>>(
      PreferredVersionNotifier.new,
    );

class PreferredVersionNotifier extends AsyncNotifier<Map<String, String>> {
  late Storage _storage;

  @override
  Future<Map<String, String>> build() async {
    _storage = await ref.watch(storageProvider.future);
    return _storage.loadVodPrefs();
  }

  Future<void> choose(String titleKey, String label) async {
    final next = {...(state.value ?? await future), titleKey: label};
    state = AsyncData(next);
    await _storage.saveVodPrefs(next);
  }
}

/// Ordem das versões: preferida → Dublado → Legendado → demais (estável).
List<String> orderLabels(List<String> labels, String? preferred) {
  int rank(String l) {
    if (l == preferred) return 0;
    if (l.contains('Dublado')) return 1;
    if (l.contains('Legendado')) return 2;
    return 3;
  }

  final indexed = [for (var i = 0; i < labels.length; i++) (i, labels[i])];
  indexed.sort((a, b) {
    final r = rank(a.$2).compareTo(rank(b.$2));
    return r != 0 ? r : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// Fontes ordenadas pela mesma regra.
List<VodSource> orderSources(List<VodSource> sources, String? preferred) {
  final order = orderLabels([for (final s in sources) s.label], preferred);
  final remaining = [...sources];
  return [
    for (final l in order)
      remaining.removeAt(remaining.indexWhere((s) => s.label == l)),
  ];
}
