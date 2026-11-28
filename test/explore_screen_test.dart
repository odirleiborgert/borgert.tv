import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/vod/explore_screen.dart';
import 'package:bbox/features/vod/vod_browse_screen.dart';
import 'package:bbox/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const items = [
  Channel(
    number: 1,
    name: 'Sintel (2010)',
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
  Channel(number: 4, name: 'Dark S01E01', url: 'http://v/4', group: 'Séries'),
];

Future<void> pump(WidgetTester tester, VodSection section) async {
  tester.view.physicalSize = const Size(1280, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final storage = MemoryStorage()
    ..vod = SavedPlaylist(
      source: 'v',
      channels: items,
      updatedAt: DateTime(2026),
    );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        tmdbTokenProvider.overrideWithValue(''),
      ],
      child: BboxApp(home: ExploreScreen(section: section)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lista todos os filmes em A–Z e filtra por categoria', (
    tester,
  ) async {
    await pump(tester, VodSection.movies);
    expect(find.text('3 filmes'), findsOneWidget);
    expect(find.text('Dark'), findsNothing);

    await tester.tap(find.text('Categoria: Todas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ficção').last);
    await tester.pumpAndSettle();
    expect(find.text('2 filmes'), findsOneWidget);
    expect(find.text('Categoria: Ficção'), findsOneWidget);

    await tester.tap(find.text('Limpar filtros'));
    await tester.pumpAndSettle();
    expect(find.text('3 filmes'), findsOneWidget);
  });

  testWidgets('ano por década e Voltar no diálogo não muda nada', (
    tester,
  ) async {
    await pump(tester, VodSection.movies);
    await tester.tap(find.text('Ano: Todos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anos 2010'));
    await tester.pumpAndSettle();
    expect(find.text('2 filmes'), findsOneWidget);

    await tester.tap(find.text('Ordem: A–Z'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5)); // fora do diálogo
    await tester.pumpAndSettle();
    expect(find.text('Ordem: A–Z'), findsOneWidget);
    expect(find.text('2 filmes'), findsOneWidget);
  });

  testWidgets('séries', (tester) async {
    await pump(tester, VodSection.series);
    expect(find.text('1 série'), findsOneWidget);
    expect(find.text('Explorar séries'), findsOneWidget);
  });
}
