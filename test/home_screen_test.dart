import 'dart:math';

import 'package:bbox/app/hero_provider.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/vod/favorites.dart';
import 'package:bbox/core/vod/watch_history.dart';
import 'package:bbox/features/home/home_screen.dart';
import 'package:bbox/features/player/playable.dart';
import 'package:bbox/features/player/player_screen.dart';
import 'package:bbox/features/vod/hero_banner.dart';
import 'package:bbox/features/vod/hero_carousel.dart';
import 'package:bbox/features/vod/poster_card.dart';
import 'package:bbox/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const vodItems = [
  Channel(number: 1, name: 'Sintel (2010)', url: 'http://v/1', group: 'A'),
  Channel(
    number: 2,
    name: 'Tears of Steel (2012)',
    url: 'http://v/2',
    group: 'A',
  ),
  Channel(number: 3, name: 'Ação Total (1990)', url: 'http://v/3', group: 'A'),
  Channel(number: 4, name: 'Big Buck (2008)', url: 'http://v/4', group: 'A'),
  Channel(number: 5, name: 'Dark S01E01', url: 'http://v/5', group: 'Séries'),
  Channel(number: 6, name: 'Lost S01E01', url: 'http://v/6', group: 'Séries'),
  Channel(number: 7, name: 'Lost S01E02', url: 'http://v/7', group: 'Séries'),
];

const liveItems = [
  Channel(number: 10, name: 'Canal Um', url: 'http://l/1', group: 'G'),
  Channel(number: 11, name: 'Canal Dois', url: 'http://l/2', group: 'G'),
];

final manyLiveItems = [
  for (var i = 0; i < 12; i++)
    Channel(
      number: 20 + i,
      name: 'Ao Vivo $i',
      url: 'http://l/m$i',
      group: 'G',
    ),
];

final playedVod = <Playable>[];
final playedChannels = <String>[];

Future<void> pump(
  WidgetTester tester, {
  bool withVod = true,
  bool withLive = true,
  bool manyLive = false,
  WatchHistory history = WatchHistory.empty,
  Favorites favorites = Favorites.empty,
  Favorites channelFavorites = Favorites.empty,
}) async {
  await tester.pumpWidget(const SizedBox());
  tester.view.physicalSize = const Size(1280, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  playedVod.clear();
  playedChannels.clear();
  final storage = MemoryStorage()
    ..history = history
    ..favorites = favorites
    ..channelFavorites = channelFavorites;
  if (withVod) {
    storage.vod = SavedPlaylist(
      source: 'v',
      channels: vodItems,
      updatedAt: DateTime(2026),
    );
  }
  if (withLive) {
    storage.playlist = SavedPlaylist(
      source: 'l',
      channels: manyLive ? [...liveItems, ...manyLiveItems] : liveItems,
      updatedAt: DateTime(2026),
    );
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        tmdbTokenProvider.overrideWithValue(''),
        randomProvider.overrideWithValue(Random(3)),
        playVodProvider.overrideWithValue(
          (context, item) async => playedVod.add(item),
        ),
        playChannelsProvider.overrideWithValue(
          (context, list, i) async => playedChannels.add(list[i].name),
        ),
      ],
      child: const BboxApp(home: Scaffold(body: HomeScreen())),
    ),
  );
  await tester.pumpAndSettle();
}

String currentHero(WidgetTester tester) =>
    tester.widget<HeroBanner>(find.byType(HeroBanner)).pick.key;

WatchEntry entry(String key, int min, {String? series, required int at}) =>
    WatchEntry(
      key: key,
      position: Duration(minutes: min),
      duration: const Duration(minutes: 100),
      updatedAt: DateTime(2026, 11, 26, 20, at),
      url: 'u',
      seriesKey: series,
    );

void main() {
  testWidgets('destaque alterna sozinho a cada 8 s, 5 pontinhos', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byType(HeroCarousel), findsOneWidget);
    expect(find.byKey(const ValueKey('hero-dot-4')), findsOneWidget);
    expect(find.byKey(const ValueKey('hero-dot-5')), findsNothing);
    // Foco longe do destaque (o foco nele também não segura a troca).
    final first = currentHero(tester);
    await tester.pump(const Duration(seconds: 8, milliseconds: 100));
    await tester.pumpAndSettle();
    expect(currentHero(tester), isNot(first));
  });

  testWidgets('clique no pontinho vai direto para o título', (tester) async {
    await pump(tester);
    final picks = tester.widget<HeroCarousel>(find.byType(HeroCarousel)).picks;
    await tester.tap(find.byKey(const ValueKey('hero-dot-3')));
    await tester.pumpAndSettle();
    expect(currentHero(tester), picks[3].key);
  });

  testWidgets('controle: → em "Mais informações" avança, ← em Assistir volta', (
    tester,
  ) async {
    await pump(tester);
    final picks = tester.widget<HeroCarousel>(find.byType(HeroCarousel)).picks;
    expect(currentHero(tester), picks[0].key);
    // Foco inicial em Assistir; → vai para Mais informações; → de novo avança.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(currentHero(tester), picks[1].key);
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(
      focused?.findAncestorWidgetOfExactType<HeroBanner>()?.pick.key,
      picks[1].key,
      reason: 'o foco segue para o novo destaque',
    );
    // Foco em Assistir do novo; ← volta para o anterior.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(currentHero(tester), picks[0].key);
    // ← no primeiro dá a volta para o último.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(currentHero(tester), picks[4].key);
  });

  testWidgets('tecla no destaque segura a troca por 8 s', (tester) async {
    await pump(tester);
    final first = currentHero(tester);
    await tester.pump(const Duration(seconds: 6));
    // → para Mais informações: não troca o título, mas reinicia a contagem.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(seconds: 6));
    expect(currentHero(tester), first);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(currentHero(tester), isNot(first));
  });

  testWidgets('Continuar assistindo junta filmes e séries, mais recente 1º', (
    tester,
  ) async {
    await pump(
      tester,
      history: WatchHistory.empty
          .record(entry('sintel|2010', 12, at: 1))
          .record(entry('dark|S01E01', 10, series: 'dark', at: 5)),
    );
    expect(find.text('Continuar assistindo'), findsOneWidget);
    final wide = tester
        .widgetList<PosterCard>(find.byType(PosterCard))
        .where((c) => c.wide)
        .toList();
    expect(wide.length, 2);
    expect(wide[0].series?.name, 'Dark');
    expect(wide[1].movie?.name, 'Sintel');
    await tester.tap(find.byWidget(wide[1]));
    await tester.pumpAndSettle();
    expect(playedVod.single.startAt, const Duration(minutes: 12));
  });

  testWidgets('Favoritos junta filmes e séries', (tester) async {
    await pump(
      tester,
      favorites: Favorites.empty.toggle('tears of steel|2012').toggle('lost'),
    );
    expect(find.text('Favoritos'), findsOneWidget);
    final row = find
        .ancestor(of: find.text('Favoritos'), matching: find.byType(Column))
        .first;
    final cards = tester
        .widgetList<PosterCard>(
          find.descendant(of: row, matching: find.byType(PosterCard)),
        )
        .toList();
    expect(cards.map((c) => c.movie?.name ?? c.series!.name), [
      'Lost',
      'Tears of Steel',
    ]);
  });

  testWidgets('Canais favoritos: Enter abre o canal', (tester) async {
    await pump(tester, channelFavorites: Favorites.empty.toggle('canal dois'));
    expect(find.text('Canais favoritos'), findsOneWidget);
    final row = find
        .ancestor(
          of: find.text('Canais favoritos'),
          matching: find.byType(Column),
        )
        .first;
    // "Canal Dois" também pode ter saído no sorteio do Ao vivo.
    await tester.ensureVisible(
      find.descendant(of: row, matching: find.text('Canal Dois')),
    );
    await tester.tap(
      find.descendant(of: row, matching: find.text('Canal Dois')),
    );
    await tester.pumpAndSettle();
    expect(playedChannels, ['Canal Dois']);
  });

  testWidgets('Ao vivo: até 5 canais sorteados, antes de Favoritos', (
    tester,
  ) async {
    await pump(
      tester,
      manyLive: true,
      favorites: Favorites.empty.toggle('lost'),
    );
    expect(find.text('Ao vivo'), findsOneWidget);
    final row = find
        .ancestor(of: find.text('Ao vivo'), matching: find.byType(Column))
        .first;
    final names = [
      for (final c in [...liveItems, ...manyLiveItems])
        if (find
            .descendant(of: row, matching: find.text(c.name))
            .evaluate()
            .isNotEmpty)
          c.name,
    ];
    expect(names.length, 5);
    expect(
      tester.getTopLeft(find.text('Ao vivo')).dy,
      lessThan(tester.getTopLeft(find.text('Favoritos')).dy),
    );
    await tester.tap(find.descendant(of: row, matching: find.text(names[2])));
    await tester.pumpAndSettle();
    expect(playedChannels, [names[2]]);
  });

  testWidgets('Ao vivo com poucos canais mostra todos', (tester) async {
    await pump(tester);
    final row = find
        .ancestor(of: find.text('Ao vivo'), matching: find.byType(Column))
        .first;
    expect(find.descendant(of: row, matching: find.text('Canal Um')), findsOne);
    expect(
      find.descendant(of: row, matching: find.text('Canal Dois')),
      findsOne,
    );
  });

  testWidgets('Ao vivo some sem lista de canais', (tester) async {
    await pump(tester, withLive: false);
    expect(find.text('Ao vivo'), findsNothing);
  });

  testWidgets('sem histórico nem favoritos: destaque e Ao vivo', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Continuar assistindo'), findsNothing);
    expect(find.text('Favoritos'), findsNothing);
    expect(find.text('Canais favoritos'), findsNothing);
    expect(find.text('Ao vivo'), findsOneWidget);
  });

  testWidgets('sem lista de filmes: canais favoritos e botão de adicionar', (
    tester,
  ) async {
    await pump(
      tester,
      withVod: false,
      channelFavorites: Favorites.empty.toggle('canal um'),
    );
    expect(find.byType(HeroCarousel), findsNothing);
    expect(find.text('Canais favoritos'), findsOneWidget);
    expect(find.text('Adicionar lista de filmes e séries'), findsOneWidget);
  });
}
