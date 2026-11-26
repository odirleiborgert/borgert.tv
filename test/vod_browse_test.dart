import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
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

Future<void> pump(
  WidgetTester tester,
  VodSection section, {
  bool withList = true,
}) async {
  final storage = MemoryStorage();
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
}
