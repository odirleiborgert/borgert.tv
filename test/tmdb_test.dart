import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bbox/core/storage.dart';
import 'package:bbox/core/vod/tmdb.dart';
import 'package:bbox/core/vod/vod_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

VodMovie movie(String name, int? year) => VodMovie(
  key: '${name.toLowerCase()}|$year',
  name: name,
  year: year,
  group: 'G',
  logo: null,
  sources: const [],
);

final searchMatrix = {
  'results': [
    {
      'id': 10,
      'title': 'Matrix Revisitado',
      'release_date': '2021-12-22',
      'popularity': 90.0,
    },
    {
      'id': 603,
      'title': 'Matrix',
      'release_date': '1999-03-31',
      'popularity': 50.0,
    },
  ],
};
final detailsMatrix = {
  'id': 603,
  'title': 'Matrix',
  'overview': 'Um hacker descobre…',
  'poster_path': '/p.jpg',
  'backdrop_path': '/b.jpg',
  'vote_average': 8.2,
  'release_date': '1999-03-31',
  'runtime': 136,
  'genres': [
    {'name': 'Ação'},
    {'name': 'Ficção científica'},
  ],
  'credits': {
    'cast': [
      for (var i = 0; i < 12; i++) {'name': 'Ator $i'},
    ],
    'crew': [
      {'name': 'Lana Wachowski', 'job': 'Director'},
      {'name': 'Fulano', 'job': 'Editor'},
    ],
  },
};

class Api {
  int requests = 0;
  int inFlight = 0;
  int maxInFlight = 0;
  int status = 200;
  Completer<void>? gate;
  Map<String, dynamic> Function(Uri u) route = (u) {
    if (u.path.endsWith('/search/movie')) return searchMatrix;
    if (u.path.endsWith('/movie/603')) return detailsMatrix;
    return {'results': []};
  };

  http.Client get client => MockClient((req) async {
    requests++;
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    if (gate != null) await gate!.future;
    inFlight--;
    if (status != 200) return http.Response('erro', status);
    return http.Response.bytes(
      utf8.encode(jsonEncode(route(req.url))),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('tmdb'));
  tearDown(() => dir.deleteSync(recursive: true));

  TmdbRepository repo(Api api) =>
      TmdbRepository(TmdbClient(api.client, 'tok'), Storage(dir));

  test('id do IMDb: dos detalhes ou dos ids externos, uma vez só', () async {
    final api = Api();
    final r = repo(api);
    final info = await r.movie(movie('Matrix', 1999));
    // Detalhes sem imdb_id (cache antigo): busca os ids externos.
    expect(info!.imdbId, isNull);
    api.route = (u) => u.path.endsWith('/movie/603/external_ids')
        ? {'imdb_id': 'tt0133093'}
        : {};
    expect(await r.imdbIdOf(info, series: false), 'tt0133093');
    final before = api.requests;
    expect(await r.imdbIdOf(info, series: false), 'tt0133093');
    expect(api.requests, before);
    const withId = TmdbInfo(id: 1, title: 'X', imdbId: 'tt1');
    expect(await r.imdbIdOf(withId, series: true), 'tt1');
    expect(TmdbInfo.fromJson(withId.toJson()).imdbId, 'tt1');
  });

  test('escolhe o resultado pelo ano e lê os detalhes', () async {
    final info = await repo(Api()).movie(movie('Matrix', 1999));
    expect(info!.id, 603);
    expect(info.title, 'Matrix');
    expect(info.year, 1999);
    expect(info.runtime, 136);
    expect(info.rating, 8.2);
    expect(info.genres, ['Ação', 'Ficção científica']);
    expect(info.cast.length, 8);
    expect(info.crew, ['Lana Wachowski']);
    expect(info.posterUrl, 'https://image.tmdb.org/t/p/w342/p.jpg');
    expect(info.backdropUrl, 'https://image.tmdb.org/t/p/w780/b.jpg');
  });

  test('sem ano e sem nome exato: pega o mais popular', () async {
    final api = Api()
      ..route = (u) {
        if (u.path.endsWith('/search/movie')) return searchMatrix;
        if (u.path.endsWith('/movie/10')) {
          return {...detailsMatrix, 'id': 10, 'title': 'Matrix Revisitado'};
        }
        return {};
      };
    expect((await repo(api).movie(movie('Matrix Re', null)))!.id, 10);
  });

  test('não encontrado fica guardado: não pergunta de novo', () async {
    final api = Api()..route = (u) => {'results': []};
    final r = repo(api);
    expect(await r.movie(movie('Nada', 2000)), isNull);
    expect(await r.movie(movie('Nada', 2000)), isNull);
    expect(api.requests, 1);
  });

  test('erro do servidor não é guardado: tenta de novo depois', () async {
    final api = Api()..status = 500;
    final r = repo(api);
    expect(await r.movie(movie('Matrix', 1999)), isNull);
    api.status = 200;
    expect((await r.movie(movie('Matrix', 1999)))!.id, 603);
  });

  test('no máximo 4 requisições ao mesmo tempo', () async {
    final api = Api()
      ..gate = Completer<void>()
      ..route = (u) => {'results': []};
    final r = repo(api);
    final all = Future.wait([
      for (var i = 0; i < 20; i++) r.movie(movie('Filme $i', 2000)),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(api.maxInFlight, 4);
    api.gate!.complete();
    await all;
    expect(api.requests, 20);
  });

  test('sem token: nada é pedido', () async {
    final api = Api();
    final r = TmdbRepository(null, Storage(dir));
    expect(await r.movie(movie('Matrix', 1999)), isNull);
    expect(api.requests, 0);
  });

  test('cache sobrevive a um novo repositório', () async {
    final api = Api();
    final r1 = repo(api);
    await r1.movie(movie('Matrix', 1999));
    await r1.flush();
    final before = api.requests;
    final r2 = repo(api);
    expect((await r2.movie(movie('Matrix', 1999)))!.id, 603);
    expect(api.requests, before);
  });

  test('série e temporada', () async {
    final api = Api()
      ..route = (u) {
        if (u.path.endsWith('/search/tv')) {
          return {
            'results': [
              {
                'id': 70523,
                'name': 'Dark',
                'first_air_date': '2017-12-01',
                'popularity': 40.0,
              },
            ],
          };
        }
        if (u.path.endsWith('/tv/70523')) {
          return {
            'id': 70523,
            'name': 'Dark',
            'overview': 'Crianças somem…',
            'poster_path': '/d.jpg',
            'first_air_date': '2017-12-01',
            'vote_average': 8.4,
            'episode_run_time': [60],
            'genres': [
              {'name': 'Drama'},
            ],
            'created_by': [
              {'name': 'Baran bo Odar'},
            ],
            'credits': {
              'cast': [
                {'name': 'Louis Hofmann'},
              ],
            },
          };
        }
        if (u.path.endsWith('/tv/70523/season/1')) {
          return {
            'episodes': [
              {'episode_number': 1, 'name': 'Segredos', 'overview': 'Jonas…'},
            ],
          };
        }
        return {};
      };
    final s = VodSeries(
      key: 'dark',
      name: 'Dark',
      year: null,
      group: 'S',
      logo: null,
      seasons: const {},
    );
    final r = repo(api);
    final info = await r.series(s);
    expect(info!.title, 'Dark');
    expect(info.crew, ['Baran bo Odar']);
    expect(info.runtime, 60);
    final season = await r.season(s, 1);
    expect(season[1]!.name, 'Segredos');
  });

  test('cache: buscas simultâneas na abertura ficam todas guardadas', () async {
    final api = Api()
      ..route = (u) {
        final q = u.queryParameters['query'];
        if (u.path.endsWith('/search/movie')) {
          return q == 'Matrix' ? searchMatrix : {'results': []};
        }
        if (u.path.endsWith('/movie/603')) return detailsMatrix;
        return {};
      };
    final r1 = repo(api);
    await Future.wait([
      r1.movie(movie('Matrix', 1999)),
      r1.movie(movie('Outro', 2000)),
      r1.movie(movie('Mais um', 2001)),
    ]);
    await r1.flush();
    final before = api.requests;
    final r2 = repo(api);
    await r2.movie(movie('Outro', 2000));
    await r2.movie(movie('Mais um', 2001));
    expect(api.requests, before, reason: 'nenhum resultado pode se perder');
  });

  test('ano da lista diferente do TMDB: cai no nome exato', () async {
    final api = Api()
      ..route = (u) {
        if (u.path.endsWith('/search/movie')) return searchMatrix;
        if (u.path.endsWith('/movie/10')) {
          return {...detailsMatrix, 'id': 10, 'title': 'Matrix Revisitado'};
        }
        if (u.path.endsWith('/movie/603')) return detailsMatrix;
        return {};
      };
    expect((await repo(api).movie(movie('Matrix', 1985)))!.id, 603);
  });

  test(
    'fila limitada: os pedidos mais novos vão primeiro e os velhos caem',
    () async {
      final api = Api()
        ..gate = Completer<void>()
        ..route = (u) => {'results': []};
      final r = TmdbRepository(
        TmdbClient(api.client, 'tok'),
        Storage(dir),
        maxWaiting: 5,
      );
      final order = <int>[];
      final all = Future.wait([
        for (var i = 0; i < 14; i++)
          r.movie(movie('Filme $i', 2000)).then<void>((_) => order.add(i)),
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      api.gate!.complete();
      await all;
      expect(
        api.requests,
        4 + 5,
        reason: '4 em voo + 5 na fila; os 5 mais velhos da fila caem',
      );
      expect(order.take(5).toSet(), {
        4,
        5,
        6,
        7,
        8,
      }, reason: 'descartados voltam logo');
    },
  );

  test(
    'aceita a chave curta (v3) como api_key e o token longo como Bearer',
    () async {
      final seen = <http.BaseRequest>[];
      final client = MockClient((req) async {
        seen.add(req);
        return http.Response('{"results": []}', 200);
      });
      await TmdbClient(
        client,
        '0123456789abcdef0123456789abcdef',
      ).movie('X', null);
      expect(
        seen.last.url.queryParameters['api_key'],
        '0123456789abcdef0123456789abcdef',
      );
      expect(seen.last.headers.containsKey('Authorization'), isFalse);
      await TmdbClient(client, 'eyJhbGciOi.longo.token').movie('X', null);
      expect(seen.last.url.queryParameters.containsKey('api_key'), isFalse);
      expect(
        seen.last.headers['Authorization'],
        'Bearer eyJhbGciOi.longo.token',
      );
    },
  );

  test('sem ano: nome exato vence o mais popular', () async {
    final api = Api()
      ..route = (u) {
        if (u.path.endsWith('/search/tv')) {
          return {
            'results': [
              {
                'id': 1,
                'name': 'Sombras da Noite',
                'original_name': 'Dark Shadows',
                'first_air_date': '1966-06-27',
                'popularity': 90.0,
              },
              {
                'id': 70523,
                'name': 'Dark',
                'original_name': 'Dark',
                'first_air_date': '2017-12-01',
                'popularity': 50.0,
              },
            ],
          };
        }
        if (u.path.endsWith('/tv/70523')) {
          return {'id': 70523, 'name': 'Dark'};
        }
        if (u.path.endsWith('/tv/1')) {
          return {'id': 1, 'name': 'Sombras da Noite'};
        }
        return {};
      };
    final s = VodSeries(
      key: 'dark',
      name: 'Dark',
      year: null,
      group: 'S',
      logo: null,
      seasons: const {},
    );
    expect((await repo(api).series(s))!.id, 70523);
  });
}
