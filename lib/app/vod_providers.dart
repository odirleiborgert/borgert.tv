import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/channel.dart';
import '../core/playlist_loader.dart';
import '../core/storage.dart';
import '../core/vod/title_parser.dart';
import '../core/vod/tmdb.dart';
import '../core/vod/vod_catalog.dart';
import '../core/xtream.dart';
import '../core/parental.dart';
import 'parental_providers.dart';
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

/// Filmes e séries que o perfil em uso pode ver; null sem lista.
final vodCatalogProvider = FutureProvider<VodCatalog?>((ref) async {
  final raw = await ref.watch(rawVodCatalogProvider.future);
  // Espera o bloqueio carregar: senão o catálogo muda logo depois.
  await ref.watch(parentalProvider.future);
  final rule = ref.watch(contentRuleProvider);
  return raw == null ? null : filterCatalog(raw, rule);
});

/// Filmes e séries da lista de destaques que o perfil pode ver; null sem
/// ela. Pequena: fica pronta bem antes do catálogo completo.
final highlightsCatalogProvider = FutureProvider<VodCatalog?>((ref) async {
  final playlist = await ref.watch(highlightsPlaylistProvider.future);
  if (playlist == null) return null;
  final raw = playlist.catalog ?? await buildCatalogAsync(playlist.channels);
  await ref.watch(parentalProvider.future);
  return filterCatalog(raw, ref.watch(contentRuleProvider));
});

/// Todos os filmes e séries da lista, sem filtro.
final rawVodCatalogProvider = FutureProvider<VodCatalog?>((ref) async {
  final playlist = await ref.watch(vodPlaylistProvider.future);
  if (playlist == null) return null;
  final episodes = await ref.watch(xtreamEpisodesProvider.future);
  final xtreamEpisodes = playlist.xtream != null && episodes.isNotEmpty;
  // Já montado na leitura da lista gravada (sem episódios Xtream a juntar).
  if (playlist.catalog != null && !xtreamEpisodes) return playlist.catalog;
  var items = playlist.channels;
  if (xtreamEpisodes) {
    // Só episódios de séries que ainda estão na lista.
    final ids = {
      for (final c in items)
        if (c.url.startsWith(kXtreamSeriesScheme))
          c.url.substring(kXtreamSeriesScheme.length),
    };
    items = [
      ...items,
      for (final e in episodes.entries)
        if (ids.contains(e.key)) ...e.value,
    ];
  }
  return buildCatalogAsync(items);
});

const _episodesFailed = 'Não consegui carregar os episódios';

/// Episódios já baixados das séries Xtream (id da série → episódios).
/// Arquivo compartilhado entre perfis.
final xtreamEpisodesProvider =
    AsyncNotifierProvider<XtreamEpisodesNotifier, Map<String, List<Channel>>>(
      XtreamEpisodesNotifier.new,
    );

class XtreamEpisodesNotifier extends AsyncNotifier<Map<String, List<Channel>>> {
  @override
  Future<Map<String, List<Channel>>> build() async =>
      (await ref.read(storageProvider.future)).loadXtreamEpisodes();

  /// Baixa de novo os episódios da série e guarda.
  /// Lança [PlaylistLoadException] se não conseguir.
  Future<void> refresh(VodSeries s) async {
    if (s.xtreamSources.isEmpty) return;
    final login = (await ref.read(vodPlaylistProvider.future))?.xtream;
    if (login == null) throw const PlaylistLoadException(_episodesFailed);
    final client = ref.read(xtreamClientProvider);
    final got = <String, List<Channel>>{};
    // Uma série do Xtream por versão: todas viram fontes do mesmo episódio.
    for (final MapEntry(key: id, value: raw) in s.xtreamSources.entries) {
      final tags = parseTitle(raw).tags;
      try {
        got[id] = await client.episodes(
          login,
          id,
          s.name,
          suffix: tags.isEmpty ? '' : ' [${tags.join('] [')}]',
        );
      } on PlaylistLoadException {
        // Outra versão pode ter vindo.
      }
    }
    if (got.isEmpty) throw const PlaylistLoadException(_episodesFailed);
    final next = {...(state.value ?? await future), ...got};
    state = AsyncData(next);
    await (await ref.read(storageProvider.future)).saveXtreamEpisodes(next);
  }
}

/// Série com episódios: no Xtream busca (ou usa os guardados se falhar).
/// Lança [PlaylistLoadException] se continuar sem nenhum episódio.
Future<VodSeries> seriesWithEpisodes(ProviderContainer c, VodSeries s) async {
  if (s.xtreamId == null) return s;
  try {
    await c.read(xtreamEpisodesProvider.notifier).refresh(s);
  } on PlaylistLoadException {
    // Sem rede: ficam os episódios guardados, se houver.
  }
  final fresh = (await c.read(vodCatalogProvider.future))?.seriesByKey(s.key);
  if (fresh == null || fresh.seasons.isEmpty) {
    throw const PlaylistLoadException(_episodesFailed);
  }
  return fresh;
}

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
