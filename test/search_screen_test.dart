import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/vod/details_screen.dart';
import 'package:bbox/features/vod/search_screen.dart';
import 'package:bbox/features/vod/vod_browse_screen.dart';
import 'package:bbox/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const items = [
  Channel(number: 1, name: 'Sintel (2010)', url: 'http://v/1', group: 'A'),
  Channel(number: 2, name: 'Ação Total (1990)', url: 'http://v/2', group: 'A'),
  Channel(number: 3, name: 'Dark S01E01', url: 'http://v/3', group: 'S'),
];

Future<void> pump(WidgetTester tester, VodSection section) async {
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
      child: BboxApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => SearchScreen(section: section),
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('campo com foco; filtra sem acento; só da seção', (tester) async {
    await pump(tester, VodSection.movies);
    expect(find.text('Buscar filmes'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'acao');
    await tester.pumpAndSettle();
    expect(find.text('Ação Total'), findsWidgets);
    expect(find.text('Sintel'), findsNothing);
    await tester.enterText(find.byType(TextField), 'dark');
    await tester.pumpAndSettle();
    expect(
      find.text('Nada com esse nome. Tente uma parte do nome.'),
      findsOneWidget,
    );
  });

  testWidgets('séries busca séries', (tester) async {
    await pump(tester, VodSection.series);
    await tester.enterText(find.byType(TextField), 'dar');
    await tester.pumpAndSettle();
    expect(find.text('Dark'), findsWidgets);
  });

  testWidgets('↓ do campo vai ao resultado e Enter abre a ficha', (
    tester,
  ) async {
    await pump(tester, VodSection.movies);
    await tester.enterText(find.byType(TextField), 'sintel');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(MovieDetailsScreen), findsOneWidget);
  });

  testWidgets('Esc volta', (tester) async {
    await pump(tester, VodSection.movies);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsNothing);
  });
}
