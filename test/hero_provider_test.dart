import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:bbox/app/hero_provider.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/vod/tmdb.dart';
import 'package:bbox/features/vod/vod_browse_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

List<Channel> movies(int n) => [
  for (var i = 0; i < n; i++)
    Channel(
      number: i,
      name: 'Filme $i (${2000 + i})',
      url: 'http://v/$i',
      group: 'G',
    ),
];

Map<String, dynamic> info(int id, {bool backdrop = true}) => TmdbInfo(
  id: id,
  title: 'T$id',
  backdropPath: backdrop ? '/b$id.jpg' : null,
).toJson();

(ProviderContainer, List<Uri>) make(
  List<Channel> items, {
  Map<String, dynamic>? cache,
  bool apiBackdrop = false,
  List<Channel>? highlights,
  Override? vodOverride,
}) {
  final calls = <Uri>[];
  final storage = MemoryStorage()
    ..vod = SavedPlaylist(
      source: 'v',
      channels: items,
      updatedAt: DateTime(2026),
    )
    ..tmdbCache = cache ?? {}
    ..highlights = highlights == null
        ? null
        : SavedPlaylist(
            source: 'h',
            channels: highlights,
            updatedAt: DateTime(2026),
          );
  final client = MockClient((req) async {
    calls.add(req.url);
    if (req.url.path.contains('/search/')) {
      return http.Response(
        jsonEncode({
          'results': [
            {
              'id': 7,
              'title': 'X',
              'release_date': '2005-01-01',
              'popularity': 1,
            },
          ],
        }),
        200,
      );
    }
    return http.Response(
      jsonEncode({
        'id': 7,
        'title': 'X',
        if (apiBackdrop) 'backdrop_path': '/api.jpg',
      }),
      200,
    );
  });
  final c = ProviderContainer(
    overrides: [
      storageProvider.overrideWith((ref) async => storage),
      tmdbTokenProvider.overrideWithValue('tok.en'),
      tmdbRepositoryProvider.overrideWith((ref) async {
        final s = await ref.watch(storageProvider.future);
        return TmdbRepository(TmdbClient(client, 'tok.en'), s);
      }),
      randomProvider.overrideWithValue(Random(1)),
      ?vodOverride,
    ],
  );
  addTearDown(c.dispose);
  return (c, calls);
}

void main() {
  test('prefere títulos já no cache com fundo, sem consultar', () async {
    final (c, calls) = make(
      movies(50),
      cache: {
        for (final i in [3, 11, 22, 30, 41])
          'movie:filme $i|${2000 + i}': info(i),
      },
    );
    final picks = await c.read(heroProvider(VodSection.movies).future);
    expect(picks.length, kHeroCount);
    expect(
      {for (final p in picks) p.movie!.name},
      {'Filme 3', 'Filme 11', 'Filme 22', 'Filme 30', 'Filme 41'},
    );
    expect(picks.every((p) => p.info!.backdropUrl != null), isTrue);
    expect(calls, isEmpty);
  });

  test('sem cache: consulta até 10 títulos (em paralelo) e usa o primeiro com fundo', () async {
    final (c, calls) = make(movies(50), apiBackdrop: true);
    final picks = await c.read(heroProvider(VodSection.movies).future);
    expect(picks.first.info!.backdropPath, '/api.jpg');
    expect(
      calls.where((u) => u.path.contains('/search/')).length,
      lessThanOrEqualTo(10),
    );
  });

  test(
    'ninguém com fundo: no máximo 10 títulos consultados, destaque sem info',
    () async {
      final (c, calls) = make(movies(50));
      final picks = await c.read(heroProvider(VodSection.movies).future);
      expect(picks.length, kHeroCount);
      expect(picks.first.info?.backdropPath, isNull);
      expect(
        calls.where((u) => u.path.contains('/search/')).length,
        lessThanOrEqualTo(10),
      );
    },
  );

  test('mesmo destaque em leituras seguidas; série na aba Séries', () async {
    final (c, _) = make([
      ...movies(5),
      const Channel(number: 99, name: 'Dark S01E01', url: 'u', group: 'S'),
    ]);
    final a = await c.read(heroProvider(VodSection.movies).future);
    final b = await c.read(heroProvider(VodSection.movies).future);
    expect(identical(a, b), isTrue);
    expect(
      (await c.read(heroProvider(VodSection.series).future))
          .single
          .series!
          .name,
      'Dark',
    );
  });

  test('TMDB travado: desiste no prazo e usa o primeiro sorteado', () async {
    final storage = MemoryStorage()
      ..vod = SavedPlaylist(
        source: 'v',
        channels: movies(5),
        updatedAt: DateTime(2026),
      );
    final hang = MockClient((req) => Completer<http.Response>().future);
    final c = ProviderContainer(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        tmdbRepositoryProvider.overrideWith(
          (ref) async => TmdbRepository(
            TmdbClient(hang, 'tok.en'),
            await ref.watch(storageProvider.future),
          ),
        ),
        randomProvider.overrideWithValue(Random(1)),
        heroBudgetProvider.overrideWithValue(const Duration(milliseconds: 200)),
      ],
    );
    addTearDown(c.dispose);
    final sw = Stopwatch()..start();
    final picks = await c.read(heroProvider(VodSection.movies).future);
    expect(picks.length, kHeroCount);
    expect(picks.first.info, isNull);
    expect(sw.elapsedMilliseconds, lessThan(2000));
  });

  List<Channel> series(int n) => [
    for (var i = 0; i < n; i++)
      Channel(
        number: 500 + i,
        name: 'Serie$i S01E01',
        url: 'http://s/$i',
        group: 'S',
      ),
  ];

  group('Início: 5 destaques', () {
    test('3 filmes e 2 séries, alternados (filme, série, filme…)', () async {
      final (c, _) = make([...movies(8), ...series(6)]);
      final picks = await c.read(homeHeroProvider.future);
      expect(picks.length, 5);
      expect(
        [for (final p in picks) p.movie != null ? 'f' : 's'],
        ['f', 's', 'f', 's', 'f'],
      );
      expect({for (final p in picks) p.key}.length, 5, reason: 'sem repetir');
    });

    test('poucas séries: completa com filmes', () async {
      final (c, _) = make([...movies(8), ...series(1)]);
      final picks = await c.read(homeHeroProvider.future);
      expect(picks.length, 5);
      expect(picks.where((p) => p.series != null).length, 1);
    });

    test('só séries: 5 séries; lista pequena: o que houver', () async {
      final (a, _) = make(series(7));
      expect((await a.read(homeHeroProvider.future)).length, 5);
      final (b, _) = make([...movies(1), ...series(1)]);
      expect((await b.read(homeHeroProvider.future)).length, 2);
    });

    test('prefere quem já tem fundo no cache', () async {
      final (c, calls) = make(
        [...movies(30), ...series(3)],
        cache: {
          'movie:filme 3|2003': info(3),
          'movie:filme 7|2007': info(7),
          'movie:filme 9|2009': info(9),
        },
      );
      final picks = await c.read(homeHeroProvider.future);
      final names = [
        for (final p in picks)
          if (p.movie != null) p.movie!.name,
      ];
      expect(names.toSet(), {'Filme 3', 'Filme 7', 'Filme 9'});
    });
  });

  group('lista de destaques', () {
    final destaques = [
      for (var i = 0; i < 6; i++)
        Channel(
          number: 900 + i,
          name: 'Novo $i (2026)',
          url: 'http://n/$i',
          group: 'N',
        ),
      for (var i = 0; i < 3; i++)
        Channel(
          number: 950 + i,
          name: 'Nova Serie $i (2026) S01E01',
          url: 'http://ns/$i',
          group: 'NS',
        ),
    ];

    test('Início e abas sorteiam só da lista de destaques', () async {
      final (c, _) = make([
        ...movies(40),
        ...series(10),
      ], highlights: destaques);
      final home = await c.read(homeHeroProvider.future);
      expect(home.length, 5);
      expect(home.every((p) => p.name.startsWith('Nov')), isTrue);
      final m = await c.read(heroProvider(VodSection.movies).future);
      expect(m.length, 5);
      expect(m.every((p) => p.name.startsWith('Novo')), isTrue);
      final s = await c.read(heroProvider(VodSection.series).future);
      expect(s.length, 3);
      expect(s.every((p) => p.name.startsWith('Nova Serie')), isTrue);
    });

    test('não espera o catálogo completo', () async {
      final (c, _) = make(
        movies(5),
        highlights: destaques,
        vodOverride: vodCatalogProvider.overrideWith(
          (ref) => Completer<Never>().future,
        ),
      );
      final home = await c
          .read(homeHeroProvider.future)
          .timeout(const Duration(seconds: 5));
      expect(home.length, 5);
    });

    test('sem séries nos destaques: aba Séries sorteia do catálogo', () async {
      final (c, _) = make([
        ...movies(5),
        ...series(4),
      ], highlights: destaques.take(6).toList());
      final s = await c.read(heroProvider(VodSection.series).future);
      expect(s.length, 4);
      expect(s.every((p) => p.name.startsWith('Serie')), isTrue);
    });
  });
}
