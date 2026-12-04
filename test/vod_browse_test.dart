import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/core/vod/favorites.dart';
import 'package:bbox/core/vod/watch_history.dart';
import 'package:bbox/features/player/playable.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/vod/details_screen.dart';
import 'package:bbox/features/vod/poster_card.dart';
import 'package:bbox/features/vod/vod_browse_screen.dart';
import 'package:bbox/features/vod/hero_banner.dart';
import 'package:bbox/features/vod/hero_carousel.dart';
import 'package:bbox/core/vod/vod_catalog.dart';
import 'package:bbox/app/hero_provider.dart';

import 'dart:async';
import 'dart:math';

import 'package:bbox/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const items = [
  Channel(
    number: 1,
    name: 'Sintel (2010) [Dublado]',
    url: 'http://v/1',
    group: 'Animação',
  ),
  Channel(
    number: 2,
    name: 'Tears of Steel (2012)',
    url: 'http://v/2',
    group: 'Ficção',
  ),
  Channel(
    number: 3,
    name: 'Ação Total (1990)',
    url: 'http://v/3',
    group: 'Ficção',
  ),
  Channel(
    number: 4,
    name: 'Dark S01E01',
    url: 'http://v/4',
    group: 'Séries | Suspense',
  ),
];

final played = <Playable>[];
late MemoryStorage storage;

Future<void> pump(
  WidgetTester tester,
  VodSection section, {
  bool withList = true,
  WatchHistory history = WatchHistory.empty,
  Favorites favorites = Favorites.empty,
  Override? heroOverride,
  Size size = const Size(1280, 2000),
}) async {
  await tester.pumpWidget(const SizedBox()); // novo ProviderScope a cada pump
  // Tela alta: o destaque ocupa o topo e as fileiras precisam aparecer.
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  played.clear();
  storage = MemoryStorage()
    ..history = history
    ..favorites = favorites;
  if (withList) {
    storage.vod = SavedPlaylist(
      source: 'v',
      channels: items,
      updatedAt: DateTime(2026),
    );
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        tmdbTokenProvider.overrideWithValue(''),
        randomProvider.overrideWithValue(Random(3)),
        ?heroOverride,
        playVodProvider.overrideWithValue(
          (context, item) async => played.add(item),
        ),
      ],
      child: BboxApp(
        home: Scaffold(body: VodBrowseScreen(section: section)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('filmes: uma fileira por grupo', (tester) async {
    await pump(tester, VodSection.movies);
    expect(find.text('Animação'), findsOneWidget);
    expect(find.text('Ficção'), findsOneWidget);
    expect(find.text('Sintel'), findsWidgets);
    expect(find.text('Dark'), findsNothing);
  });

  testWidgets('capa sem imagem mostra o nome uma vez só', (tester) async {
    await pump(tester, VodSection.movies);
    final named = find.ancestor(
      of: find.byType(NamePoster),
      matching: find.byType(PosterCard),
    );
    expect(named, findsWidgets);
    final card = tester.widget<PosterCard>(named.first);
    final name = card.movie!.name;
    expect(
      find.descendant(of: named.first, matching: find.text(name)),
      findsOneWidget,
    );
  });

  testWidgets('séries mostram só séries', (tester) async {
    await pump(tester, VodSection.series);
    expect(find.text('Séries | Suspense'), findsOneWidget);
    expect(find.text('Dark'), findsWidgets);
    expect(find.text('Sintel'), findsNothing);
  });

  testWidgets('Enter na capa abre a ficha', (tester) async {
    await pump(tester, VodSection.movies);
    await tester.tap(find.widgetWithText(PosterCard, 'Sintel').first);
    await tester.pumpAndSettle();
    expect(find.byType(MovieDetailsScreen), findsOneWidget);
  });

  testWidgets('teclado: ↓ chega às capas e Enter abre', (tester) async {
    await pump(tester, VodSection.movies);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<PosterCard>(),
      isNotNull,
      reason: '↓ do destaque vai para uma capa',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(MovieDetailsScreen), findsOneWidget);
  });

  testWidgets('→ no fim da fileira para, não pula de categoria', (
    tester,
  ) async {
    await pump(tester, VodSection.movies);
    // ↓ do destaque cai na primeira fileira (Animação: só "Sintel").
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<PosterCard>(),
      isNotNull,
    );
    final before = FocusManager.instance.primaryFocus;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus,
      before,
      reason: 'última capa da fileira: → fica parado, não vai para outro grupo',
    );
  });

  testWidgets('→ anda dentro da fileira enquanto há capas', (tester) async {
    await pump(tester, VodSection.movies);
    // Desce até a fileira "Ficção" (2 filmes) e entra nela.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    final first = FocusManager.instance.primaryFocus;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus,
      isNot(first),
      reason: 'ainda há capa à direita: → anda para a próxima',
    );
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<PosterCard>(),
      isNotNull,
    );
  });

  testWidgets('sem campo de busca na tela (a busca é pela lupa)', (
    tester,
  ) async {
    await pump(tester, VodSection.movies);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('sem lista → aviso', (tester) async {
    await pump(tester, VodSection.movies, withList: false);
    expect(find.text('Adicione uma lista de filmes e séries'), findsOneWidget);
  });

  WatchEntry entry(String key, int min, {String? series, int at = 0}) =>
      WatchEntry(
        key: key,
        position: Duration(minutes: min),
        duration: const Duration(minutes: 100),
        updatedAt: DateTime(2026, 11, 26, 20, at),
        url: 'u',
        seriesKey: series,
      );

  testWidgets('Continuar assistindo e Favoritos no topo; Enter toca do ponto', (
    tester,
  ) async {
    await pump(
      tester,
      VodSection.movies,
      history: WatchHistory.empty.record(entry('sintel|2010', 12)),
      favorites: Favorites.empty.toggle('tears of steel|2012'),
    );
    expect(find.text('Continuar assistindo'), findsOneWidget);
    expect(find.text('Favoritos'), findsOneWidget);
    final cards = tester.widgetList<PosterCard>(find.byType(PosterCard));
    expect(cards.every((c) => c.wide), isTrue, reason: 'fileiras em 16:9');
    final cont = cards.where((c) => c.progress != null);
    expect(cont.length, 1, reason: 'só o Continuar tem progresso');
    expect(cont.single.movie!.name, 'Sintel');
    final continueY = tester.getTopLeft(find.text('Continuar assistindo')).dy;
    expect(continueY, lessThan(tester.getTopLeft(find.text('Favoritos')).dy));
    await tester.tap(find.widgetWithText(PosterCard, 'Sintel').first);
    await tester.pumpAndSettle();
    expect(played.single.startAt, const Duration(minutes: 12));
    expect(played.single.progressKey, 'sintel|2010');
  });

  testWidgets('sem histórico nem favoritos: sem essas fileiras', (
    tester,
  ) async {
    await pump(tester, VodSection.movies);
    expect(find.text('Continuar assistindo'), findsNothing);
    expect(find.text('Favoritos'), findsNothing);
  });

  testWidgets('séries: Continuar mostra o episódio e toca dele', (
    tester,
  ) async {
    await pump(
      tester,
      VodSection.series,
      history: WatchHistory.empty.record(
        entry('dark|S01E01', 10, series: 'dark'),
      ),
    );
    expect(find.text('Continuar assistindo'), findsOneWidget);
    expect(find.text('T1 · E01'), findsOneWidget);
    await tester.tap(find.text('T1 · E01'));
    await tester.pumpAndSettle();
    expect(played.single.startAt, const Duration(minutes: 10));
    expect(played.single.seriesKey, 'dark');
    expect(played.single.progressKey, 'dark|S01E01');
  });

  testWidgets('Delete no Continuar pede confirmação e remove', (tester) async {
    await pump(
      tester,
      VodSection.movies,
      history: WatchHistory.empty.record(entry('sintel|2010', 12)),
    );
    await tester.sendKeyEvent(
      LogicalKeyboardKey.arrowDown,
    ); // primeira capa (Continuar) já tem o foco
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(find.text('Remover de Continuar assistindo?'), findsOneWidget);
    await tester.tap(find.text('Remover'));
    await tester.pumpAndSettle();
    expect(find.text('Continuar assistindo'), findsNothing);
  });

  testWidgets(
    'destaque: título, foco em Assistir, Mais informações abre a ficha',
    (tester) async {
      await pump(tester, VodSection.movies);
      expect(find.byType(HeroBanner), findsOneWidget);
      final hero = find.byType(HeroBanner);
      expect(
        find.descendant(of: hero, matching: find.text('Assistir')),
        findsOneWidget,
      );
      final focused = FocusManager.instance.primaryFocus?.context;
      expect(
        focused?.findAncestorWidgetOfExactType<HeroBanner>(),
        isNotNull,
        reason: 'foco inicial no destaque',
      );
      await tester.tap(find.text('Mais informações'));
      await tester.pumpAndSettle();
      expect(find.byType(MovieDetailsScreen), findsOneWidget);
    },
  );

  testWidgets('destaque: Assistir toca; com progresso vira Continuar', (
    tester,
  ) async {
    await pump(tester, VodSection.movies);
    final pick = await ProviderScope.containerOf(
      tester.element(find.byType(HeroBanner)),
    ).read(heroProvider(VodSection.movies).future);
    final key = pick.first.movie!.key;
    await tester.tap(
      find.descendant(
        of: find.byType(HeroBanner),
        matching: find.text('Assistir'),
      ),
    );
    await tester.pumpAndSettle();
    expect(played.single.progressKey, key);
    expect(played.single.startAt, Duration.zero);

    await pump(
      tester,
      VodSection.movies,
      history: WatchHistory.empty.record(entry(key, 12)),
    );
    await tester.tap(
      find.descendant(
        of: find.byType(HeroBanner),
        matching: find.text('Continuar'),
      ),
    );
    await tester.pumpAndSettle();
    expect(played.single.startAt, const Duration(minutes: 12));
  });

  testWidgets(
    'catálogo montando: destaques da lista de destaques já aparecem',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final catalog = Completer<VodCatalog?>();
      final s = MemoryStorage()
        ..vod = SavedPlaylist(
          source: 'v',
          channels: items,
          updatedAt: DateTime(2026),
        )
        ..highlights = SavedPlaylist(
          source: 'h',
          channels: const [
            Channel(
              number: 9,
              name: 'Lançamento (2026)',
              url: 'http://n/1',
              group: 'N',
            ),
          ],
          updatedAt: DateTime(2026),
        );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageProvider.overrideWith((ref) async => s),
            tmdbTokenProvider.overrideWithValue(''),
            vodCatalogProvider.overrideWith((ref) => catalog.future),
          ],
          child: BboxApp(
            home: Scaffold(body: VodBrowseScreen(section: VodSection.movies)),
          ),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(HeroCarousel), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(HeroCarousel),
          matching: find.text('Lançamento'),
        ),
        findsOneWidget,
      );
      expect(find.text('Animação'), findsNothing);

      final carousel = tester.state(find.byType(HeroCarousel));
      catalog.complete(buildCatalog(items));
      await tester.pumpAndSettle();
      expect(find.text('Animação'), findsOneWidget);
      expect(
        tester.state(find.byType(HeroCarousel)),
        same(carousel),
        reason: 'o carrossel continua o mesmo quando as fileiras chegam',
      );
    },
  );

  testWidgets('destaque carregando: foco já vai para a primeira capa', (
    tester,
  ) async {
    await pump(
      tester,
      VodSection.movies,
      heroOverride: heroProvider.overrideWith(
        (ref, section) => Completer<List<HeroPick>>().future,
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<PosterCard>(),
      isNotNull,
    );
  });

  testWidgets('TV comum 960x540: título do destaque abaixo da barra', (
    tester,
  ) async {
    await pump(tester, VodSection.movies, size: const Size(960, 540));
    final hero = find.byType(HeroBanner);
    final pick = await ProviderScope.containerOf(tester.element(hero))
        .read(heroProvider(VodSection.movies).future);
    final title = find.descendant(
      of: hero,
      matching: find.text(pick.first.name),
    );
    expect(tester.getTopLeft(title).dy, greaterThanOrEqualTo(64));
  });

  testWidgets('voltar ao destaque pelo controle rola até o topo', (
    tester,
  ) async {
    await pump(tester, VodSection.movies, size: const Size(960, 540));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
    }
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(focused?.findAncestorWidgetOfExactType<HeroBanner>(), isNotNull);
    final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(list.position.pixels, 0);
  });
}
