import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../storage.dart';
import 'title_parser.dart';
import 'vod_catalog.dart';

const _api = 'https://api.themoviedb.org/3';
const _img = 'https://image.tmdb.org/t/p';

/// Dados de um filme ou série vindos do TMDB.
class TmdbInfo {
  const TmdbInfo({
    required this.id,
    required this.title,
    this.overview,
    this.posterPath,
    this.backdropPath,
    this.rating,
    this.year,
    this.runtime,
    this.genres = const [],
    this.cast = const [],
    this.crew = const [],
    this.imdbId,
  });

  final int id;

  /// "tt0133093" (para as legendas online); null em cache antigo.
  final String? imdbId;
  final String title;
  final String? overview;
  final String? posterPath;
  final String? backdropPath;
  final double? rating;
  final int? year;

  /// Minutos (filme) ou duração típica do episódio (série).
  final int? runtime;
  final List<String> genres;
  final List<String> cast;

  /// Direção (filme) ou criação (série).
  final List<String> crew;

  String? get posterUrl => posterPath == null ? null : '$_img/w342$posterPath';

  /// Fundo grande (destaque/ficha na TV).
  String? get backdropUrlLarge =>
      backdropPath == null ? null : '$_img/w1280$backdropPath';
  String? get backdropUrl =>
      backdropPath == null ? null : '$_img/w780$backdropPath';

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'overview': overview,
    'poster': posterPath,
    'backdrop': backdropPath,
    'rating': rating,
    'year': year,
    'runtime': runtime,
    'genres': genres,
    'cast': cast,
    'crew': crew,
    if (imdbId != null) 'imdb': imdbId,
  };

  factory TmdbInfo.fromJson(Map<String, dynamic> j) => TmdbInfo(
    id: j['id'] as int,
    title: j['title'] as String,
    overview: j['overview'] as String?,
    posterPath: j['poster'] as String?,
    backdropPath: j['backdrop'] as String?,
    rating: (j['rating'] as num?)?.toDouble(),
    year: j['year'] as int?,
    runtime: j['runtime'] as int?,
    genres: List<String>.from(j['genres'] as List? ?? const []),
    cast: List<String>.from(j['cast'] as List? ?? const []),
    crew: List<String>.from(j['crew'] as List? ?? const []),
    imdbId: j['imdb'] as String?,
  );
}

class TmdbEpisodeInfo {
  const TmdbEpisodeInfo({this.name, this.overview});
  final String? name;
  final String? overview;
}

/// Erro de rede/servidor: não deve ser guardado no cache.
class TmdbException implements Exception {
  const TmdbException(this.message);
  final String message;
}

int? _yearOf(Object? date) {
  final s = date as String?;
  if (s == null || s.length < 4) return null;
  return int.tryParse(s.substring(0, 4));
}

String? _nonEmpty(Object? v) {
  final s = v as String?;
  return (s == null || s.isEmpty) ? null : s;
}

/// Acesso direto à API (token "API Read Access Token").
class TmdbClient {
  TmdbClient(this._client, this._token);
  final http.Client _client;
  final String _token;

  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, String> query,
  ) async {
    // Chave curta (v3, 32 caracteres) vai na URL; o token longo vai no cabeçalho.
    final shortKey = !_token.contains('.');
    final uri = Uri.parse('$_api$path').replace(
      queryParameters: {
        'language': 'pt-BR',
        if (shortKey) 'api_key': _token,
        ...query,
      },
    );
    final http.Response res;
    try {
      res = await _client
          .get(
            uri,
            headers: {
              if (!shortKey) 'Authorization': 'Bearer $_token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      throw const TmdbException('sem conexão');
    }
    if (res.statusCode != 200) throw TmdbException('HTTP ${res.statusCode}');
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  /// Resultado com ano igual (±1); sem ano, o mais popular.
  /// Ano igual (±1) primeiro; senão nome exato; senão o mais popular.
  Map<String, dynamic>? _pick(
    List results,
    String name,
    int? year,
    String dateField,
  ) {
    final list = results.cast<Map<String, dynamic>>();
    if (list.isEmpty) return null;
    if (year != null) {
      for (final r in list) {
        final y = _yearOf(r[dateField]);
        if (y != null && (y - year).abs() <= 1) return r;
      }
      // Ano da lista costuma vir errado (lançamento no Brasil, dublagem).
    }
    final key = normalizeKey(name);
    bool exact(Map<String, dynamic> r) => [
      r['title'],
      r['name'],
      r['original_title'],
      r['original_name'],
    ].any((t) => t is String && normalizeKey(t) == key);
    final exacts = list.where(exact).toList();
    return (exacts.isEmpty ? list : exacts).reduce(
      (a, b) =>
          ((a['popularity'] as num?) ?? 0) >= ((b['popularity'] as num?) ?? 0)
          ? a
          : b,
    );
  }

  Future<TmdbInfo?> movie(String name, int? year) async {
    final search = await _get('/search/movie', {
      'query': name,
      'include_adult': 'false',
    });
    final hit = _pick(
      search['results'] as List? ?? const [],
      name,
      year,
      'release_date',
    );
    if (hit == null) return null;
    final d = await _get('/movie/${hit['id']}', {
      'append_to_response': 'credits',
    });
    final credits = d['credits'] as Map<String, dynamic>? ?? const {};
    return TmdbInfo(
      id: d['id'] as int,
      imdbId: _nonEmpty(d['imdb_id']),
      title: (d['title'] as String?) ?? name,
      overview: _nonEmpty(d['overview']),
      posterPath: d['poster_path'] as String?,
      backdropPath: d['backdrop_path'] as String?,
      rating: (d['vote_average'] as num?)?.toDouble(),
      year: _yearOf(d['release_date']),
      runtime: d['runtime'] as int?,
      genres: [
        for (final g in d['genres'] as List? ?? const []) g['name'] as String,
      ],
      cast: [
        for (final c in (credits['cast'] as List? ?? const []).take(8))
          c['name'] as String,
      ],
      crew: [
        for (final c in credits['crew'] as List? ?? const [])
          if (c['job'] == 'Director') c['name'] as String,
      ],
    );
  }

  Future<TmdbInfo?> tv(String name, int? year) async {
    final search = await _get('/search/tv', {
      'query': name,
      'include_adult': 'false',
    });
    final hit = _pick(
      search['results'] as List? ?? const [],
      name,
      year,
      'first_air_date',
    );
    if (hit == null) return null;
    final d = await _get('/tv/${hit['id']}', {
      'append_to_response': 'credits,external_ids',
    });
    final credits = d['credits'] as Map<String, dynamic>? ?? const {};
    final runtimes = d['episode_run_time'] as List? ?? const [];
    return TmdbInfo(
      id: d['id'] as int,
      imdbId: _nonEmpty((d['external_ids'] as Map?)?['imdb_id']),
      title: (d['name'] as String?) ?? name,
      overview: _nonEmpty(d['overview']),
      posterPath: d['poster_path'] as String?,
      backdropPath: d['backdrop_path'] as String?,
      rating: (d['vote_average'] as num?)?.toDouble(),
      year: _yearOf(d['first_air_date']),
      runtime: runtimes.isEmpty ? null : runtimes.first as int?,
      genres: [
        for (final g in d['genres'] as List? ?? const []) g['name'] as String,
      ],
      cast: [
        for (final c in (credits['cast'] as List? ?? const []).take(8))
          c['name'] as String,
      ],
      crew: [
        for (final c in d['created_by'] as List? ?? const [])
          c['name'] as String,
      ],
    );
  }

  /// Id do IMDb pelos ids externos (cache antigo, sem o campo).
  Future<String?> imdbId(int id, {required bool series}) async {
    final d = await _get(
      '/${series ? 'tv' : 'movie'}/$id/external_ids',
      const {},
    );
    return _nonEmpty(d['imdb_id']);
  }

  Future<Map<int, TmdbEpisodeInfo>> season(int tvId, int season) async {
    final d = await _get('/tv/$tvId/season/$season', const {});
    return {
      for (final e in d['episodes'] as List? ?? const [])
        e['episode_number'] as int: TmdbEpisodeInfo(
          name: _nonEmpty(e['name']),
          overview: _nonEmpty(e['overview']),
        ),
    };
  }
}

/// TMDB com cache no aparelho (inclusive "não encontrado") e fila de no máximo
/// 4 requisições. Sem cliente (sem token), sempre devolve null.
class TmdbRepository {
  TmdbRepository(this._client, this._storage, {this.maxWaiting = 100});

  /// Pedidos esperando na fila; acima disso os mais velhos são descartados.
  final int maxWaiting;
  final TmdbClient? _client;
  final Storage _storage;

  static const _maxInFlight = 4;
  int _inFlight = 0;
  final _waiting = Queue<Completer<void>>();

  Map<String, dynamic>? _cache;
  final _pending = <String, Future<Object?>>{};
  Timer? _saveTimer;

  Future<Map<String, dynamic>>? _cacheLoad;

  /// Um único carregamento, mesmo com várias buscas ao mesmo tempo.
  Future<Map<String, dynamic>> _loadCache() =>
      _cacheLoad ??= _storage.loadTmdbCache().then((c) => _cache = c);

  /// Espera o cache do aparelho carregar.
  Future<void> ready() => _loadCache();

  /// Dados já guardados (sem rede); null se não houver ou não carregou.
  TmdbInfo? cachedMovie(VodMovie m) => _cachedInfo('movie:${m.key}');
  TmdbInfo? cachedSeries(VodSeries s) => _cachedInfo('tv:${s.key}');

  TmdbInfo? _cachedInfo(String key) {
    final v = _cache?[key];
    return v is Map ? TmdbInfo.fromJson(Map<String, dynamic>.from(v)) : null;
  }

  Future<TmdbInfo?> movie(VodMovie m) =>
      _info('movie:${m.key}', () => _client!.movie(m.name, m.year));

  Future<TmdbInfo?> series(VodSeries s) =>
      _info('tv:${s.key}', () => _client!.tv(s.name, s.year));

  Future<Map<int, TmdbEpisodeInfo>> season(VodSeries s, int n) async {
    final info = await series(s);
    if (info == null || _client == null) return const {};
    final key = 'season:${info.id}:$n';
    final cache = await _loadCache();
    final cached = cache[key];
    if (cached is Map) {
      return {
        for (final e in cached.entries)
          int.parse(e.key as String): TmdbEpisodeInfo(
            name: (e.value as Map)['n'] as String?,
            overview: (e.value as Map)['o'] as String?,
          ),
      };
    }
    try {
      final result = await _limited(() => _client.season(info.id, n));
      cache[key] = {
        for (final e in result.entries)
          '${e.key}': {'n': e.value.name, 'o': e.value.overview},
      };
      _scheduleSave();
      return result;
    } on TmdbException {
      return const {};
    }
  }

  Future<TmdbInfo?> _info(
    String key,
    Future<TmdbInfo?> Function() fetch,
  ) async {
    if (_client == null) return null;
    final cache = await _loadCache();
    if (cache.containsKey(key)) {
      final v = cache[key];
      return v == null
          ? null
          : TmdbInfo.fromJson(Map<String, dynamic>.from(v as Map));
    }
    final inFlight = _pending[key];
    if (inFlight != null) return await inFlight as TmdbInfo?;
    final f = () async {
      try {
        final info = await _limited(fetch);
        cache[key] = info?.toJson(); // null = não encontrado, também guardado
        _scheduleSave();
        return info;
      } on TmdbException {
        return null; // rede/servidor: tenta de novo numa próxima vez
      } finally {
        _pending.remove(key);
      }
    }();
    _pending[key] = f;
    return f;
  }

  /// Id do IMDb do título; busca uma vez se o cache for de antes do campo.
  Future<String?> imdbIdOf(TmdbInfo info, {required bool series}) async {
    if (info.imdbId != null) return info.imdbId;
    final client = _client;
    if (client == null) return null;
    final cache = await _loadCache();
    final key = 'imdb:${series ? 'tv' : 'movie'}:${info.id}';
    if (cache.containsKey(key)) return cache[key] as String?;
    try {
      final id = await _limited(() => client.imdbId(info.id, series: series));
      cache[key] = id;
      _scheduleSave();
      return id;
    } on TmdbException {
      return null;
    }
  }

  Future<T> _limited<T>(Future<T> Function() task) async {
    if (_inFlight >= _maxInFlight) {
      final c = Completer<void>();
      _waiting.addLast(c);
      // Rolando uma lista grande: os pedidos velhos (capas que já saíram da
      // tela) caem; o provider é recriado se a capa voltar.
      while (_waiting.length > maxWaiting) {
        _waiting.removeFirst().completeError(const TmdbException('descartado'));
      }
      await c.future; // a vaga é passada direto por quem terminou
    } else {
      _inFlight++;
    }
    try {
      return await task();
    } finally {
      if (_waiting.isNotEmpty) {
        _waiting.removeLast().complete(); // o mais novo primeiro
      } else {
        _inFlight--;
      }
    }
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), flush);
  }

  /// Grava o cache agora.
  Future<void> flush() async {
    _saveTimer?.cancel();
    final c = _cache;
    if (c != null) await _storage.saveTmdbCache(c);
  }
}
