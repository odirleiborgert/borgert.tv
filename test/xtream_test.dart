import 'dart:convert';

import 'package:bbox/core/playlist_loader.dart';
import 'package:bbox/core/xtream.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const login = XtreamLogin(
  server: 'http://s:8080',
  username: 'u',
  password: 'p',
);

/// Servidor falso: responde por `action`.
XtreamClient fakeServer(
  Map<String, Object?> byAction, {
  int status = 200,
  List<Uri>? calls,
}) => XtreamClient(
  MockClient((req) async {
    calls?.add(req.url);
    final action = req.url.queryParameters['action'] ?? '';
    final body = byAction.containsKey(action)
        ? byAction[action]
        : action.isEmpty
        ? {
            'user_info': {'auth': 1},
          }
        : const [];
    return http.Response(
      body is String ? body : jsonEncode(body),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }),
);

Matcher failsWith(String msg) => throwsA(
  isA<PlaylistLoadException>().having((e) => e.message, 'message', msg),
);

void main() {
  test('normaliza servidor', () {
    expect(normalizeXtreamServer('meu.tv:8080/'), 'http://meu.tv:8080');
    expect(
      normalizeXtreamServer('https://x.tv/player_api.php?username=a'),
      'https://x.tv',
    );
    expect(
      normalizeXtreamServer('http://x.tv:81/get.php?u=1'),
      'http://x.tv:81',
    );
    expect(normalizeXtreamServer('  http://x.tv  '), 'http://x.tv');
    expect(
      () => normalizeXtreamServer(''),
      throwsA(isA<PlaylistLoadException>()),
    );
    expect(
      () => normalizeXtreamServer('ftp://x.tv'),
      throwsA(isA<PlaylistLoadException>()),
    );
  });

  test('rótulo não mostra a senha', () {
    expect(login.label, 'Xtream: s:8080 · u');
    expect(login.label.contains('p '), isFalse);
  });

  test('login ida e volta em JSON', () {
    final back = XtreamLogin.fromJson(login.toJson());
    expect(back.server, 'http://s:8080');
    expect(back.username, 'u');
    expect(back.password, 'p');
  });

  test('live mapeia canais', () async {
    final c = fakeServer({
      'get_live_categories': [
        {'category_id': '1', 'category_name': 'Esportes'},
      ],
      'get_live_streams': [
        {
          'num': '3',
          'name': 'ESPN',
          'stream_id': '77',
          'stream_icon': 'http://l/e.png',
          'epg_channel_id': 'espn.br',
          'category_id': '1',
        },
        {'name': 'Sem cat', 'stream_id': 9, 'category_id': '99'},
      ],
    });
    final r = await c.live(login);
    expect(r.channels, hasLength(2));
    final a = r.channels[0];
    expect(a.number, 3);
    expect(a.name, 'ESPN');
    expect(a.url, 'http://s:8080/live/u/p/77.ts');
    expect(a.group, 'Esportes');
    expect(a.tvgId, 'espn.br');
    expect(a.logo, 'http://l/e.png');
    final b = r.channels[1];
    expect(b.group, 'Outros');
    expect(b.number, 2);
    expect(b.logo, isNull);
    expect(b.tvgId, isNull);
    expect(r.epgUrl, 'http://s:8080/xmltv.php?username=u&password=p');
  });

  test('vod mapeia filmes e séries', () async {
    final c = fakeServer({
      'get_vod_categories': [
        {'category_id': '2', 'category_name': 'Ação'},
      ],
      'get_vod_streams': [
        {
          'name': 'Filme (2020)',
          'stream_id': 5,
          'container_extension': 'mkv',
          'stream_icon': 'http://i/f.jpg',
          'category_id': '2',
        },
        {'name': 'Outro', 'stream_id': '6', 'category_id': '2'},
      ],
      'get_series_categories': [
        {'category_id': '3', 'category_name': 'Drama'},
      ],
      'get_series': [
        {
          'name': 'Série X',
          'series_id': '40',
          'cover': 'http://c',
          'category_id': '3',
        },
      ],
    });
    final r = await c.vod(login);
    expect(r.epgUrl, isNull);
    final byName = {for (final ch in r.channels) ch.name: ch};
    expect(byName['Filme (2020)']!.url, 'http://s:8080/movie/u/p/5.mkv');
    expect(byName['Filme (2020)']!.group, 'Ação');
    expect(byName['Filme (2020)']!.logo, 'http://i/f.jpg');
    expect(byName['Outro']!.url, 'http://s:8080/movie/u/p/6.mp4');
    expect(byName['Série X']!.url, '${kXtreamSeriesScheme}40');
    expect(byName['Série X']!.group, 'Drama');
    expect(byName['Série X']!.logo, 'http://c');
  });

  test('episodes mapeia temporadas (mapa e lista)', () async {
    final ep = {
      'id': '100',
      'episode_num': '2',
      'season': '1',
      'container_extension': 'mp4',
    };
    final ep2 = {'id': 101, 'episode_num': 1, 'season': 2};
    for (final episodes in [
      {
        '1': [ep],
        '2': [ep2],
      },
      [
        [ep],
        [ep2],
      ],
    ]) {
      final c = fakeServer({
        'get_series_info': {'episodes': episodes},
      });
      final list = await c.episodes(login, '40', 'Série X');
      expect(list.map((e) => e.name), ['Série X S01E02', 'Série X S02E01']);
      expect(list[0].url, 'http://s:8080/series/u/p/100.mp4');
      expect(list[1].url, 'http://s:8080/series/u/p/101.mp4');
    }
  });

  test('episodes sem episódios devolve vazio', () async {
    final c = fakeServer({
      'get_series_info': {'episodes': <String, Object>{}},
    });
    expect(await c.episodes(login, '40', 'Série X'), isEmpty);
    final c2 = fakeServer({
      'get_series_info': {'info': {}},
    });
    expect(await c2.episodes(login, '40', 'Série X'), isEmpty);
  });

  test('auth 0 → Usuário ou senha incorretos', () {
    final c = fakeServer({
      '': {
        'user_info': {'auth': 0},
      },
    });
    expect(c.live(login), failsWith('Usuário ou senha incorretos'));
  });

  test('HTTP 500 → Não consegui falar com o servidor', () {
    final c = fakeServer({}, status: 500);
    expect(c.live(login), failsWith('Não consegui falar com o servidor'));
  });

  test('exceção de rede → Não consegui falar com o servidor', () {
    final c = XtreamClient(MockClient((_) async => throw Exception('rede')));
    expect(c.vod(login), failsWith('Não consegui falar com o servidor'));
  });

  test('HTML → Esse servidor não parece Xtream', () {
    final c = fakeServer({'': '<html>oi</html>'});
    expect(c.live(login), failsWith('Esse servidor não parece Xtream'));
  });

  test('senha com caracteres especiais', () async {
    const l = XtreamLogin(
      server: 'http://s:8080',
      username: 'u',
      password: 'a@b/c#',
    );
    final calls = <Uri>[];
    final c = fakeServer({
      'get_live_streams': [
        {'name': 'A', 'stream_id': 1},
      ],
    }, calls: calls);
    final r = await c.live(l);
    expect(r.channels.single.url, 'http://s:8080/live/u/a%40b%2Fc%23/1.ts');
    expect(calls.first.queryParameters['password'], 'a@b/c#');
    expect(calls.first.path, '/player_api.php');

    final bad = fakeServer({
      '': {
        'user_info': {'auth': 0},
      },
    });
    try {
      await bad.live(l);
      fail('devia falhar');
    } on PlaylistLoadException catch (e) {
      expect(e.message.contains('a@b'), isFalse);
    }
  });

  test(
    'episodes: grupos como mapa, lista solta e temporada pela chave',
    () async {
      for (final episodes in <Object>[
        {
          '1': {
            '0': {'id': '100', 'episode_num': '1'},
            '2': {'id': '101', 'episode_num': '2'},
          },
        },
        [
          {'id': '100', 'episode_num': 1, 'season': 1},
          {'id': '101', 'episode_num': 2, 'season': 1},
        ],
        {
          '1': [
            {'id': '100', 'episode_num': 1},
            {'id': '101', 'episode_num': 2},
          ],
        },
      ]) {
        final c = fakeServer({
          'get_series_info': {'episodes': episodes},
        });
        final list = await c.episodes(login, '40', 'Série X');
        expect(list.map((e) => e.name), [
          'Série X S01E01',
          'Série X S01E02',
        ], reason: '$episodes');
      }
    },
  );

  test('episodes com sufixo de versão', () async {
    final c = fakeServer({
      'get_series_info': {
        'episodes': {
          '1': [
            {'id': '100', 'episode_num': 1, 'season': 1},
          ],
        },
      },
    });
    final list = await c.episodes(
      login,
      '40',
      'Série X',
      suffix: ' [Legendado]',
    );
    expect(list.single.name, 'Série X S01E01 [Legendado]');
  });

  test('epgUrl do login', () {
    expect(login.epgUrl, 'http://s:8080/xmltv.php?username=u&password=p');
  });
}
