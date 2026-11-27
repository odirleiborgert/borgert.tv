import 'dart:convert';

import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/playlist_loader.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/vod/vod_catalog.dart';
import 'package:bbox/core/xtream.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

const login = XtreamLogin(
  server: 'tv.com:8080/',
  username: ' u ',
  password: 'p',
);

/// Servidor Xtream falso com um canal, um filme e uma série.
class XEnv {
  XEnv() {
    container = ProviderContainer(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        xtreamClientProvider.overrideWithValue(
          XtreamClient(
            MockClient((req) async {
              if (offline) throw Exception('rede');
              final a = req.url.queryParameters['action'] ?? '';
              final Object body = switch (a) {
                '' => {
                  'user_info': {'auth': auth},
                },
                'get_live_streams' => [
                  {'name': live, 'stream_id': 1},
                ],
                'get_vod_streams' => [
                  {'name': 'Filme', 'stream_id': 2},
                ],
                'get_series' => series,
                'get_series_categories' => [
                  {'category_id': '3', 'category_name': 'Drama'},
                ],
                'get_series_info' => {
                  'info': {'id': req.url.queryParameters['series_id']},
                  'episodes': {
                    '1': [
                      for (var i = 1; i <= episodes; i++)
                        {
                          'id': '${req.url.queryParameters['series_id']}$i',
                          'episode_num': i,
                          'season': 1,
                        },
                    ],
                  },
                },
                _ => const [],
              };
              return http.Response(jsonEncode(body), 200);
            }),
          ),
        ),
      ],
    );
  }
  final storage = MemoryStorage();
  late final ProviderContainer container;
  int auth = 1;
  bool offline = false;
  String live = 'Canal 1';
  int episodes = 2;
  List<Map<String, Object>> series = [
    {'name': 'Série X', 'series_id': '40', 'category_id': '3'},
  ];

  PlaylistNotifier notifier(PlaylistKind k) =>
      container.read(playlistsProvider(k).notifier);

  Future<VodSeries> seriesX() async =>
      (await container.read(vodCatalogProvider.future))!.series.single;
}

void main() {
  test('addXtream em canais preenche canais e filmes vazios', () async {
    final e = XEnv();
    addTearDown(e.container.dispose);
    await e.notifier(PlaylistKind.channels).addXtream(login);
    final ch = e.storage.playlist!;
    expect(ch.xtream!.server, 'http://tv.com:8080');
    expect(ch.xtream!.username, 'u');
    expect(ch.source, 'http://tv.com:8080');
    expect(ch.channels.single.name, 'Canal 1');
    expect(ch.epgUrl, 'http://tv.com:8080/xmltv.php?username=u&password=p');
    final vod = e.storage.vod!;
    expect(vod.xtream!.username, 'u');
    expect(vod.epgUrl, isNull);
    expect(vod.channels.map((c) => c.name), ['Filme', 'Série X']);
    expect(
      (await e.container.read(vodPlaylistProvider.future))!.xtream,
      isNotNull,
    );
  });

  test('addXtream não troca filmes já existentes', () async {
    final e = XEnv()
      ..storage.vod = SavedPlaylist(
        source: 'http://m3u',
        channels: sampleChannels,
        updatedAt: DateTime(2026),
      );
    addTearDown(e.container.dispose);
    await e.notifier(PlaylistKind.channels).addXtream(login);
    expect(e.storage.vod!.source, 'http://m3u');
    expect(e.storage.playlist!.xtream, isNotNull);
  });

  test('addXtream pela tela de filmes também preenche canais vazios', () async {
    final e = XEnv();
    addTearDown(e.container.dispose);
    await e.notifier(PlaylistKind.vod).addXtream(login);
    expect(e.storage.vod!.xtream, isNotNull);
    expect(e.storage.playlist!.channels.single.name, 'Canal 1');
    expect(e.storage.playlist!.epgUrl, contains('xmltv.php'));
  });

  test('guia digitado vence xmltv', () async {
    final e = XEnv();
    addTearDown(e.container.dispose);
    await e
        .notifier(PlaylistKind.channels)
        .addXtream(login, epgUrl: ' http://meu/guia.xml ');
    expect(e.storage.playlist!.epgUrl, 'http://meu/guia.xml');
  });

  test('login errado não salva nada', () async {
    final e = XEnv()..auth = 0;
    addTearDown(e.container.dispose);
    await expectLater(
      e.notifier(PlaylistKind.channels).addXtream(login),
      throwsA(isA<PlaylistLoadException>()),
    );
    expect(e.storage.playlist, isNull);
    expect(e.storage.vod, isNull);
  });

  test('usuário vazio pede preenchimento', () async {
    final e = XEnv();
    addTearDown(e.container.dispose);
    await expectLater(
      e
          .notifier(PlaylistKind.channels)
          .addXtream(
            const XtreamLogin(server: 'tv.com', username: ' ', password: 'p'),
          ),
      throwsA(
        isA<PlaylistLoadException>().having(
          (x) => x.message,
          'message',
          'Preencha o usuário e a senha',
        ),
      ),
    );
  });

  test('reload xtream atualiza; com rede fora mantém lista', () async {
    final e = XEnv();
    addTearDown(e.container.dispose);
    final n = e.notifier(PlaylistKind.channels);
    await n.addXtream(login);
    e.live = 'Canal novo';
    await n.reload();
    expect(e.storage.playlist!.channels.single.name, 'Canal novo');
    expect(e.storage.playlist!.xtream, isNotNull);
    e.offline = true;
    await expectLater(n.reload(), throwsA(isA<PlaylistLoadException>()));
    expect(e.storage.playlist!.channels.single.name, 'Canal novo');
    expect(
      (await e.container.read(playlistProvider.future))!.channels.single.name,
      'Canal novo',
    );
  });

  test('série sem episódios até abrir; seriesWithEpisodes guarda', () async {
    final e = XEnv();
    addTearDown(e.container.dispose);
    await e.notifier(PlaylistKind.vod).addXtream(login);
    final s = await e.seriesX();
    expect(s.xtreamId, '40');
    expect(s.group, 'Drama');
    expect(s.seasons, isEmpty);
    final full = await seriesWithEpisodes(e.container, s);
    expect(full.seasons[1]!.map((x) => x.episode), [1, 2]);
    expect(e.storage.xtreamEpisodes['40'], hasLength(2));
    expect((await e.seriesX()).seasons[1], hasLength(2));
  });

  test(
    'refresh falhando: sem episódios lança; com guardados devolve',
    () async {
      final e = XEnv();
      addTearDown(e.container.dispose);
      await e.notifier(PlaylistKind.vod).addXtream(login);
      e.offline = true;
      await expectLater(
        seriesWithEpisodes(e.container, await e.seriesX()),
        throwsA(
          isA<PlaylistLoadException>().having(
            (x) => x.message,
            'message',
            'Não consegui carregar os episódios',
          ),
        ),
      );
      e.offline = false;
      await seriesWithEpisodes(e.container, await e.seriesX());
      e.offline = true;
      final again = await seriesWithEpisodes(e.container, await e.seriesX());
      expect(again.seasons[1], hasLength(2));
    },
  );

  test('série que veio vazia do servidor avisa', () async {
    final e = XEnv()..episodes = 0;
    addTearDown(e.container.dispose);
    await e.notifier(PlaylistKind.vod).addXtream(login);
    await expectLater(
      seriesWithEpisodes(e.container, await e.seriesX()),
      throwsA(isA<PlaylistLoadException>()),
    );
  });

  test('episódios de série que saiu da lista não aparecem', () async {
    final e = XEnv();
    addTearDown(e.container.dispose);
    e.storage.xtreamEpisodes = {
      '999': const [
        Channel(number: 0, name: 'Velha S01E01', url: 'http://v', group: ''),
      ],
    };
    await e.notifier(PlaylistKind.vod).addXtream(login);
    final c = (await e.container.read(vodCatalogProvider.future))!;
    expect(c.series.map((s) => s.name), ['Série X']);
  });

  test('remover vod limpa episódios', () async {
    final e = XEnv();
    addTearDown(e.container.dispose);
    final n = e.notifier(PlaylistKind.vod);
    await n.addXtream(login);
    await seriesWithEpisodes(e.container, await e.seriesX());
    await n.remove();
    expect(e.storage.xtreamEpisodes, isEmpty);
    expect(await e.container.read(xtreamEpisodesProvider.future), isEmpty);
  });

  test(
    'trocar a lista de filmes por outro login apaga episódios antigos',
    () async {
      final e = XEnv();
      addTearDown(e.container.dispose);
      final n = e.notifier(PlaylistKind.vod);
      await n.addXtream(login);
      await seriesWithEpisodes(e.container, await e.seriesX());
      expect(e.storage.xtreamEpisodes, isNotEmpty);
      await n.addXtream(
        const XtreamLogin(server: 'outro.tv', username: 'b', password: 'q'),
      );
      expect(e.storage.xtreamEpisodes, isEmpty);
      final s = await e.seriesX();
      expect(s.seasons, isEmpty);
      // Atualizar a mesma lista mantém os episódios.
      await seriesWithEpisodes(e.container, s);
      await n.reload();
      expect(e.storage.xtreamEpisodes, isNotEmpty);
    },
  );

  test('versões da mesma série: busca todas e junta as fontes', () async {
    final e = XEnv()
      ..series = [
        {'name': 'Round 6 [Dublado]', 'series_id': '1'},
        {'name': 'Round 6 [Legendado]', 'series_id': '2'},
      ];
    addTearDown(e.container.dispose);
    await e.notifier(PlaylistKind.vod).addXtream(login);
    final full = await seriesWithEpisodes(e.container, await e.seriesX());
    final ep = full.seasons[1]!.first;
    expect(ep.sources.map((x) => x.label), ['Dublado', 'Legendado']);
    expect(ep.sources.map((x) => x.url), [
      'http://tv.com:8080/series/u/p/11.mp4',
      'http://tv.com:8080/series/u/p/21.mp4',
    ]);
  });

  test('guia vazio numa lista Xtream volta ao guia do servidor', () async {
    final e = XEnv();
    addTearDown(e.container.dispose);
    final n = e.notifier(PlaylistKind.channels);
    await n.addXtream(login, epgUrl: 'http://meu/guia.xml');
    await n.setEpgUrl('');
    expect(
      e.storage.playlist!.epgUrl,
      'http://tv.com:8080/xmltv.php?username=u&password=p',
    );
  });
}
