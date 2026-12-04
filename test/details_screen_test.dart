import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/vod/tmdb.dart';
import 'package:bbox/core/vod/vod_catalog.dart';
import 'package:bbox/core/vod/watch_history.dart';
import 'package:bbox/core/xtream.dart';
import 'package:bbox/features/player/playable.dart';
import 'package:bbox/features/vod/details_screen.dart';
import 'package:bbox/features/vod/play.dart';
import 'package:bbox/features/vod/poster_card.dart';
import 'package:bbox/widgets/backdrop_image.dart';
import 'package:bbox/main.dart';

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const items = [
  Channel(
    number: 1,
    name: 'Sintel (2010) [Dublado]',
    url: 'http://v/dub',
    group: 'A',
  ),
  Channel(
    number: 2,
    name: 'Sintel (2010) [Legendado]',
    url: 'http://v/leg',
    group: 'A',
  ),
  Channel(number: 3, name: 'Matrix (1999)', url: 'http://v/matrix', group: 'A'),
  Channel(number: 4, name: 'Dark S01E01', url: 'http://v/d11', group: 'S'),
  Channel(number: 5, name: 'Dark S01E02', url: 'http://v/d12', group: 'S'),
  Channel(number: 6, name: 'Dark S02E01', url: 'http://v/d21', group: 'S'),
];

const matrixInfo = TmdbInfo(
  id: 603,
  // Título do TMDB no idioma original: a ficha usa o nome da lista.
  title: '黑客帝国',
  overview: 'Um hacker descobre a verdade.',
  year: 1999,
  runtime: 136,
  rating: 8.2,
  genres: ['Ação', 'Ficção científica'],
  cast: ['Keanu Reeves', 'Laurence Fishburne'],
  crew: ['Lana Wachowski'],
);

late MemoryStorage storage;
final played = <Playable>[];

Future<VodCatalog> pump(
  WidgetTester tester,
  Widget Function(VodCatalog c) screen, {
  WatchHistory history = WatchHistory.empty,
}) async {
  played.clear();
  storage = MemoryStorage()
    ..history = history
    ..vod = SavedPlaylist(
      source: 'v',
      channels: items,
      updatedAt: DateTime(2026),
    );
  final catalog = buildCatalog(items);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        tmdbTokenProvider.overrideWithValue(''),
        playVodProvider.overrideWithValue(
          (context, item) async => played.add(item),
        ),
        movieInfoProvider.overrideWith(
          (ref, key) async => key == 'matrix|1999' ? matrixInfo : null,
        ),
        seasonInfoProvider.overrideWith(
          (ref, arg) async => arg.$2 == 1
              ? {2: const TmdbEpisodeInfo(name: 'Mentiras')}
              : const <int, TmdbEpisodeInfo>{},
        ),
      ],
      child: BboxApp(home: screen(catalog)),
    ),
  );
  await tester.pumpAndSettle();
  return catalog;
}

VodMovie movie(VodCatalog c, String name) =>
    c.movies.firstWhere((m) => m.name == name);

void main() {
  testWidgets('ficha com dados do TMDB', (tester) async {
    await pump(tester, (c) => MovieDetailsScreen(movie: movie(c, 'Matrix')));
    expect(find.text('Matrix'), findsWidgets);
    expect(find.text('黑客帝国'), findsNothing);
    expect(find.text('Um hacker descobre a verdade.'), findsOneWidget);
    expect(find.textContaining('1999'), findsWidgets);
    expect(find.textContaining('Ação, Ficção científica'), findsOneWidget);
    expect(find.textContaining('★ 8,2'), findsOneWidget);
    expect(find.textContaining('2h16'), findsOneWidget);
    expect(
      find.text('Elenco: Keanu Reeves, Laurence Fishburne'),
      findsOneWidget,
    );
    expect(find.text('Direção: Lana Wachowski'), findsOneWidget);
  });

  testWidgets('sem TMDB mostra nome e ano da lista', (tester) async {
    await pump(tester, (c) => MovieDetailsScreen(movie: movie(c, 'Sintel')));
    expect(find.text('Sintel'), findsWidgets);
    expect(find.textContaining('2010'), findsWidgets);
  });

  testWidgets('versão única: Assistir abre o player direto', (tester) async {
    await pump(tester, (c) => MovieDetailsScreen(movie: movie(c, 'Matrix')));
    await tester.tap(find.text('Assistir'));
    await tester.pumpAndSettle();
    expect(played.single.source.url, 'http://v/matrix');
  });

  testWidgets('várias versões: escolhe e lembra a preferida', (tester) async {
    await pump(tester, (c) => MovieDetailsScreen(movie: movie(c, 'Sintel')));
    await tester.tap(find.text('Assistir'));
    await tester.pumpAndSettle();
    expect(find.text('Escolha a versão'), findsOneWidget);
    await tester.tap(find.text('Legendado'));
    await tester.pumpAndSettle();
    expect(played.single.source.url, 'http://v/leg');
    expect(storage.vodPrefs['sintel|2010'], 'Legendado');
  });

  testWidgets(
    'botão sai da tela com a escolha da versão aberta (destaque girou): '
    'o filme abre mesmo assim',
    (tester) async {
      final show = ValueNotifier(true);
      await pump(
        tester,
        (c) => ValueListenableBuilder(
          valueListenable: show,
          builder: (_, on, _) => on
              ? Consumer(
                  builder: (context, ref, _) => TextButton(
                    onPressed: () =>
                        playMovie(context, ref, movie(c, 'Sintel')),
                    child: const Text('Assistir'),
                  ),
                )
              : const SizedBox(),
        ),
      );
      await tester.tap(find.text('Assistir'));
      await tester.pumpAndSettle();
      expect(find.text('Escolha a versão'), findsOneWidget);
      show.value = false;
      await tester.pumpAndSettle();
      await tester.tap(find.text('Legendado'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(played.single.source.url, 'http://v/leg');
      expect(storage.vodPrefs['sintel|2010'], 'Legendado');
    },
  );

  testWidgets('série: temporadas, episódios e títulos do TMDB', (tester) async {
    await pump(tester, (c) => SeriesDetailsScreen(series: c.series.single));
    expect(find.text('Temporada 1'), findsOneWidget);
    expect(find.text('Temporada 2'), findsOneWidget);
    expect(find.text('E01 · Episódio 1'), findsOneWidget);
    expect(find.text('E02 · Mentiras'), findsOneWidget);
    await tester.tap(find.text('Temporada 2'));
    await tester.pumpAndSettle();
    expect(find.text('E01 · Episódio 1'), findsOneWidget);
    expect(find.text('E02 · Mentiras'), findsNothing);
    await tester.tap(find.text('E01 · Episódio 1'));
    await tester.pumpAndSettle();
    expect(played.single.source.url, 'http://v/d21');
  });

  testWidgets('Esc volta', (tester) async {
    await pump(
      tester,
      (c) => Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => MovieDetailsScreen(movie: movie(c, 'Matrix')),
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.byType(MovieDetailsScreen), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(MovieDetailsScreen), findsNothing);
  });

  WatchEntry entry(String key, Duration pos, {String? series, int at = 0}) =>
      WatchEntry(
        key: key,
        position: pos,
        duration: const Duration(minutes: 50),
        updatedAt: DateTime(2026, 1, 1, 10, at),
        url: 'u',
        seriesKey: series,
      );

  testWidgets('filme com progresso: Continuar 05:12 e Assistir do início', (
    tester,
  ) async {
    await pump(
      tester,
      (c) => MovieDetailsScreen(movie: movie(c, 'Matrix')),
      history: WatchHistory.empty.record(
        entry('matrix|1999', const Duration(minutes: 5, seconds: 12)),
      ),
    );
    expect(find.text('Continuar 5:12'), findsOneWidget);
    await tester.tap(find.text('Continuar 5:12'));
    await tester.pumpAndSettle();
    expect(played.single.startAt, const Duration(minutes: 5, seconds: 12));
    expect(played.single.progressKey, 'matrix|1999');
    played.clear();
    await tester.tap(find.text('Assistir do início'));
    await tester.pumpAndSettle();
    expect(played.single.startAt, Duration.zero);
  });

  testWidgets('sem progresso: só Assistir, com progressKey', (tester) async {
    await pump(tester, (c) => MovieDetailsScreen(movie: movie(c, 'Matrix')));
    expect(find.textContaining('Continuar'), findsNothing);
    await tester.tap(find.text('Assistir'));
    await tester.pumpAndSettle();
    expect(played.single.progressKey, 'matrix|1999');
  });

  testWidgets('favoritar pelo botão e pela tecla S', (tester) async {
    await pump(tester, (c) => MovieDetailsScreen(movie: movie(c, 'Matrix')));
    await tester.tap(find.text('Favoritar'));
    await tester.pumpAndSettle();
    expect(storage.favorites.keys, ['matrix|1999']);
    expect(find.text('Favorito'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pumpAndSettle();
    expect(storage.favorites.keys, isEmpty);
  });

  testWidgets(
    'série: episódio visto ✓, Continuar aponta para o próximo e encadeia',
    (tester) async {
      await pump(
        tester,
        (c) => SeriesDetailsScreen(series: c.series.single),
        history: WatchHistory.empty.record(
          entry('dark|S01E01', const Duration(minutes: 49), series: 'dark'),
        ),
      );
      expect(find.text('✓'), findsOneWidget);
      expect(find.text('Continuar T1 · E02'), findsOneWidget);
      await tester.tap(find.text('Continuar T1 · E02'));
      await tester.pumpAndSettle();
      final p = played.single;
      expect(p.source.url, 'http://v/d12');
      expect(p.seriesKey, 'dark');
      expect(p.nextLabel, 'Dark · T2 · E01');
      final next = await p.next!();
      expect(next!.source.url, 'http://v/d21', reason: 'vira de temporada');
    },
  );

  testWidgets(
    'sem fundo do TMDB: capa com nome acima do título; com fundo: tela cheia',
    (tester) async {
      await pump(tester, (c) => MovieDetailsScreen(movie: movie(c, 'Sintel')));
      expect(find.byType(NamePoster), findsOneWidget);
      expect(find.byType(BackdropImage), findsOneWidget);
    },
  );

  group('série Xtream', () {
    var offline = false;

    Future<void> pumpX(WidgetTester tester) async {
      played.clear();
      const marker = Channel(
        number: 1,
        name: 'Série X',
        url: '${kXtreamSeriesScheme}40',
        group: 'Drama',
      );
      storage = MemoryStorage()
        ..vod = SavedPlaylist(
          source: 'http://s:8080',
          channels: const [marker],
          updatedAt: DateTime(2026),
          xtream: const XtreamLogin(
            server: 'http://s:8080',
            username: 'u',
            password: 'p',
          ),
        );
      final series = buildCatalog(const [marker]).series.single;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageProvider.overrideWith((ref) async => storage),
            tmdbTokenProvider.overrideWithValue(''),
            playVodProvider.overrideWithValue(
              (context, item) async => played.add(item),
            ),
            xtreamClientProvider.overrideWithValue(
              XtreamClient(
                MockClient((req) async {
                  if (offline) throw Exception('rede');
                  return http.Response(
                    jsonEncode({
                      'episodes': {
                        '1': [
                          {'id': '101', 'episode_num': 1, 'season': 1},
                          {'id': '102', 'episode_num': 2, 'season': 1},
                        ],
                      },
                    }),
                    200,
                  );
                }),
              ),
            ),
          ],
          child: BboxApp(home: SeriesDetailsScreen(series: series)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('ficha de série Xtream busca episódios e lista temporadas', (
      tester,
    ) async {
      offline = false;
      await pumpX(tester);
      expect(find.text('Temporada 1'), findsOneWidget);
      expect(find.text('E02 · Episódio 2'), findsOneWidget);
      await tester.tap(find.text('E02 · Episódio 2'));
      await tester.pumpAndSettle();
      expect(played.single.source.url, 'http://s:8080/series/u/p/102.mp4');
    });

    testWidgets('ficha mostra erro e Tentar de novo busca outra vez', (
      tester,
    ) async {
      offline = true;
      await pumpX(tester);
      expect(find.text('Não consegui carregar os episódios'), findsOneWidget);
      expect(find.text('Temporada 1'), findsNothing);
      offline = false;
      await tester.tap(find.text('Tentar de novo'));
      await tester.pumpAndSettle();
      expect(find.text('Temporada 1'), findsOneWidget);
    });

    testWidgets('Assistir sem episódios avisa', (tester) async {
      offline = true;
      await pumpX(tester);
      await tester.tap(find.textContaining('Assistir').first);
      await tester.pumpAndSettle();
      expect(played, isEmpty);
      expect(
        find.text('Não consegui carregar os episódios'),
        findsAtLeastNWidgets(2),
      );
    });
  });
}
