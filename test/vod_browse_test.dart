import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/core/vod/favorites.dart';
import 'package:bbox/core/vod/watch_history.dart';
import 'package:bbox/features/player/playable.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/vod/details_screen.dart';
import 'package:bbox/features/vod/vod_browse_screen.dart';
import 'package:bbox/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
}) async {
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

  testWidgets('séries mostram só séries', (tester) async {
    await pump(tester, VodSection.series);
    expect(find.text('Séries | Suspense'), findsOneWidget);
    expect(find.text('Dark'), findsWidgets);
    expect(find.text('Sintel'), findsNothing);
  });

  testWidgets('busca filtra (sem acento)', (tester) async {
    await pump(tester, VodSection.movies);
    await tester.enterText(find.byType(TextField), 'acao');
    await tester.pumpAndSettle();
    expect(find.text('Ação Total'), findsWidgets);
    expect(find.text('Sintel'), findsNothing);
  });

  testWidgets('Enter na capa abre a ficha', (tester) async {
    await pump(tester, VodSection.movies);
    await tester.tap(find.text('Sintel').first);
    await tester.pumpAndSettle();
    expect(find.byType(MovieDetailsScreen), findsOneWidget);
  });

  testWidgets('teclado: ↓ sai da busca para as capas e Enter abre', (
    tester,
  ) async {
    await pump(tester, VodSection.movies);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(MovieDetailsScreen), findsOneWidget);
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
    final continueY = tester.getTopLeft(find.text('Continuar assistindo')).dy;
    expect(continueY, lessThan(tester.getTopLeft(find.text('Favoritos')).dy));
    await tester.tap(find.text('Sintel').first);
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
    ); // busca → primeira capa (Continuar)
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(find.text('Remover de Continuar assistindo?'), findsOneWidget);
    await tester.tap(find.text('Remover'));
    await tester.pumpAndSettle();
    expect(find.text('Continuar assistindo'), findsNothing);
  });
}
