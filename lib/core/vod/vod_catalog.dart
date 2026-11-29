import '../channel.dart';
import '../xtream.dart';
import 'title_parser.dart';

/// Uma versão tocável de um filme ou episódio.
class VodSource {
  const VodSource({
    required this.url,
    required this.label,
    this.logo,
    this.userAgent,
    this.referrer,
  });
  final String url;

  /// "Dublado", "Legendado · 4K", "Original"…
  final String label;
  final String? logo;
  final String? userAgent;
  final String? referrer;
}

class VodMovie {
  VodMovie({
    required this.key,
    required this.name,
    required this.year,
    required this.group,
    required this.logo,
    required this.sources,
  }) : searchKey = normalizeKey(name);

  final String key;
  final String name;
  final int? year;
  final String group;
  final String? logo;
  final List<VodSource> sources;
  final String searchKey;
}

class VodEpisode {
  VodEpisode({
    required this.seriesKey,
    required this.season,
    required this.episode,
    required this.sources,
  });
  final String seriesKey;
  final int season;
  final int episode;
  final List<VodSource> sources;

  String get code =>
      'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';

  /// Identidade estável do episódio (progresso, favoritos).
  String get key => '$seriesKey|$code';
}

class VodSeries {
  VodSeries({
    required this.key,
    required this.name,
    required this.year,
    required this.group,
    required this.logo,
    required this.seasons,
    this.xtreamSources = const {},
  }) : searchKey = normalizeKey(name);

  final String key;
  final String name;
  final int? year;
  final String group;
  final String? logo;

  /// Séries do Xtream que formam este título (id → nome na lista; uma por
  /// versão, ex.: Dublado/Legendado). Episódios são buscados ao abrir a ficha.
  final Map<String, String> xtreamSources;

  /// Primeiro id do Xtream; null se não veio do Xtream.
  String? get xtreamId =>
      xtreamSources.isEmpty ? null : xtreamSources.keys.first;

  /// Temporada → episódios, ambos em ordem crescente.
  final Map<int, List<VodEpisode>> seasons;
  final String searchKey;

  int get episodeCount => seasons.values.fold(0, (n, l) => n + l.length);
}

class VodCatalog {
  VodCatalog({required this.movies, required this.series})
    : movieGroups = _groups(movies.map((m) => m.group)),
      seriesGroups = _groups(series.map((s) => s.group));

  final List<VodMovie> movies;
  final List<VodSeries> series;
  final List<String> movieGroups;
  final List<String> seriesGroups;

  static List<String> _groups(Iterable<String> all) {
    final seen = <String>{};
    return [
      for (final g in all)
        if (seen.add(g)) g,
    ];
  }

  List<VodMovie> moviesIn(String group) => [
    for (final m in movies)
      if (m.group == group) m,
  ];

  List<VodSeries> seriesIn(String group) => [
    for (final s in series)
      if (s.group == group) s,
  ];

  List<VodMovie> searchMovies(String q) {
    final k = normalizeKey(q);
    if (k.isEmpty) return const [];
    return [
      for (final m in movies)
        if (m.searchKey.contains(k)) m,
    ];
  }

  List<VodSeries> searchSeries(String q) {
    final k = normalizeKey(q);
    if (k.isEmpty) return const [];
    return [
      for (final s in series)
        if (s.searchKey.contains(k)) s,
    ];
  }

  VodMovie? movieByKey(String key) {
    for (final m in movies) {
      if (m.key == key) return m;
    }
    return null;
  }

  VodSeries? seriesByKey(String key) {
    for (final s in series) {
      if (s.key == key) return s;
    }
    return null;
  }
}

/// Monta filmes e séries a partir dos itens da lista.
/// Versões do mesmo título (Dublado/Legendado/4K…) viram um item com várias fontes.
VodCatalog buildCatalog(List<Channel> items) {
  final b = _CatalogBuilder();
  for (final c in items) {
    b.add(c);
  }
  return b.build();
}

/// Monta o catálogo item a item, com o título já lido (gravado junto da
/// lista). Usado na leitura da lista, noutro isolate.
class VodCatalogBuilder {
  final _b = _CatalogBuilder();
  void add(Channel c, ParsedTitle t) => _b.add(c, t);
  VodCatalog build() => _b.build();
}

class _CatalogBuilder {
  final movies = <String, _MovieAcc>{};
  final series = <String, _SeriesAcc>{};

  /// Rótulos de versão se repetem muito: uma cópia só.
  final _labels = <String, String>{};

  void add(Channel c, [ParsedTitle? parsed]) {
    final t = parsed ?? parseTitle(c.name);
    if (c.url.startsWith(kXtreamSeriesScheme)) {
      final key = normalizeKey(t.name);
      final acc = series.putIfAbsent(
        key,
        () => _SeriesAcc(t.name, t.year, c.group),
      );
      acc.xtream[c.url.substring(kXtreamSeriesScheme.length)] = c.name;
      acc
        ..group = c.group
        ..logo = c.logo ?? acc.logo
        ..year ??= t.year;
      return;
    }
    final label = versionLabel(t.tags);
    final source = VodSource(
      url: c.url,
      label: _labels.putIfAbsent(label, () => label),
      logo: c.logo,
      userAgent: c.userAgent,
      referrer: c.referrer,
    );
    if (t.isEpisode) {
      final key = normalizeKey(t.name);
      final acc = series.putIfAbsent(
        key,
        () => _SeriesAcc(t.name, t.year, c.group),
      );
      acc.logo ??= c.logo;
      acc.year ??= t.year;
      (acc.episodes[t.season! * 100000 + t.episode!] ??= _EpisodeAcc(
        t.season!,
        t.episode!,
      )).sources.add(source, c.group);
    } else {
      final acc = movies.putIfAbsent(
        t.key,
        () => _MovieAcc(t.name, t.year, c.group),
      );
      acc.logo ??= c.logo;
      acc.sources.add(source, c.group);
    }
  }

  List<VodMovie> buildMovies() => [
    for (final e in movies.entries)
      VodMovie(
        key: e.key,
        name: e.value.name,
        year: e.value.year,
        group: e.value.group,
        logo: e.value.logo,
        sources: e.value.sources.build(),
      ),
  ];

  VodCatalog build() => VodCatalog(
    movies: buildMovies(),
    series: [for (final e in series.entries) _buildSeries(e.key, e.value)],
  );
}

VodSeries _buildSeries(String key, _SeriesAcc acc) {
  final bySeason = <int, List<VodEpisode>>{};
  for (final ep in acc.episodes.values) {
    (bySeason[ep.season] ??= []).add(
      VodEpisode(
        seriesKey: key,
        season: ep.season,
        episode: ep.episode,
        sources: ep.sources.build(),
      ),
    );
  }
  final seasons = <int, List<VodEpisode>>{};
  for (final s in bySeason.keys.toList()..sort()) {
    seasons[s] = bySeason[s]!..sort((a, b) => a.episode.compareTo(b.episode));
  }
  return VodSeries(
    key: key,
    name: acc.name,
    year: acc.year,
    group: acc.group,
    logo: acc.logo,
    seasons: seasons,
    xtreamSources: acc.xtream,
  );
}

/// Listas grandes: monta em partes, deixando a tela respirar entre elas.
/// Fica no mesmo isolate de propósito: mandar a lista para outro isolate
/// copiaria centenas de milhares de itens (memória de TV Box).
Future<VodCatalog> buildCatalogAsync(List<Channel> items) async {
  if (items.length <= 3000) return buildCatalog(items);
  const step = 3000;
  final b = _CatalogBuilder();
  for (var i = 0; i < items.length; i += step) {
    final end = i + step < items.length ? i + step : items.length;
    for (var j = i; j < end; j++) {
      b.add(items[j]);
    }
    await Future<void>.delayed(Duration.zero);
  }
  final movies = b.buildMovies();
  final series = <VodSeries>[];
  var n = 0;
  for (final e in b.series.entries) {
    series.add(_buildSeries(e.key, e.value));
    if (++n % 500 == 0) await Future<void>.delayed(Duration.zero);
  }
  return VodCatalog(movies: movies, series: series);
}

class _MovieAcc {
  _MovieAcc(this.name, this.year, this.group);
  final String name;
  final int? year;
  final String group;
  String? logo;
  final sources = _Sources();
}

class _SeriesAcc {
  _SeriesAcc(this.name, this.year, this.group);
  final String name;
  int? year;
  String group;
  String? logo;
  final xtream = <String, String>{};
  final episodes = <int, _EpisodeAcc>{};
}

class _EpisodeAcc {
  _EpisodeAcc(this.season, this.episode);
  final int season;
  final int episode;
  final sources = _Sources();
}

/// Versões de um título: o mesmo endereço (o título em duas categorias) entra
/// uma vez só; rótulos repetidos ganham a categoria ou um número, para o
/// "Escolha a versão" não mostrar "Original" duas vezes.
class _Sources {
  final _list = <VodSource>[];
  final _groups = <String>[];
  final _urls = <String>{};

  void add(VodSource s, String group) {
    if (!_urls.add(s.url)) return;
    _list.add(s);
    _groups.add(group);
  }

  List<VodSource> build() {
    final count = <String, int>{};
    for (final s in _list) {
      count[s.label] = (count[s.label] ?? 0) + 1;
    }
    if (count.values.every((n) => n == 1)) return _list;
    final out = <VodSource>[];
    final seen = <String, int>{};
    for (var i = 0; i < _list.length; i++) {
      final s = _list[i];
      if (count[s.label] == 1) {
        out.add(s);
        continue;
      }
      final same = [
        for (var j = 0; j < _list.length; j++)
          if (_list[j].label == s.label) _groups[j],
      ];
      final label = same.toSet().length == same.length
          ? '${s.label} · ${_groups[i]}'
          : '${s.label} · opção ${seen[s.label] = (seen[s.label] ?? 0) + 1}';
      out.add(
        VodSource(
          url: s.url,
          label: label,
          logo: s.logo,
          userAgent: s.userAgent,
          referrer: s.referrer,
        ),
      );
    }
    return out;
  }
}
