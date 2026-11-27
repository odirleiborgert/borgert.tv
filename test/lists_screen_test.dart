import 'package:bbox/app/providers.dart';
import 'package:bbox/core/playlist_loader.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/xtream.dart';
import 'package:bbox/features/lists/lists_screen.dart';
import 'package:bbox/features/epg/epg_settings_dialog.dart';
import 'package:bbox/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

Future<MemoryStorage> pumpLists(WidgetTester tester, {int status = 200}) async {
  final storage = MemoryStorage()
    ..playlist = SavedPlaylist(
      source: 'http://lista/canais.m3u',
      channels: sampleChannels,
      updatedAt: DateTime(2026, 11, 26, 9, 10),
    )
    ..vod = SavedPlaylist(
      source: r'C:\listas\filmes.m3u',
      channels: sampleChannels.take(2).toList(),
      updatedAt: DateTime(2026, 11, 26, 9, 30),
    );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        playlistLoaderProvider.overrideWithValue(
          PlaylistLoader(
            MockClient((_) async => http.Response('erro', status)),
          ),
        ),
      ],
      child: const BboxApp(home: Scaffold(body: ListsScreen())),
    ),
  );
  await tester.pumpAndSettle();
  return storage;
}

void main() {
  testWidgets('mostra as duas listas com contagem, origem e data', (
    tester,
  ) async {
    await pumpLists(tester);
    expect(find.text('Canais'), findsOneWidget);
    expect(find.text('Filmes e séries'), findsOneWidget);
    expect(find.text('3 canais'), findsOneWidget);
    expect(find.text('2 títulos'), findsOneWidget);
    expect(find.textContaining('link:'), findsOneWidget);
    expect(find.textContaining('arquivo: filmes.m3u'), findsOneWidget);
    expect(find.text('atualizada 26/11 09:10'), findsOneWidget);
    expect(find.text('Atualizar'), findsOneWidget);
    expect(find.text('Importar de novo'), findsOneWidget);
  });

  testWidgets('remover filmes pede confirmação e mantém canais', (
    tester,
  ) async {
    final storage = await pumpLists(tester);
    await tester.tap(find.text('Remover').last);
    await tester.pumpAndSettle();
    expect(find.text('Remover a lista de filmes e séries?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(storage.vod, isNotNull);
    await tester.tap(find.text('Remover').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remover'));
    await tester.pumpAndSettle();
    expect(storage.vod, isNull);
    expect(storage.playlist, isNotNull);
    expect(find.text('Nenhuma lista'), findsOneWidget);
  });

  testWidgets('atualizar com erro mostra a mensagem e mantém a lista', (
    tester,
  ) async {
    final storage = await pumpLists(tester, status: 404);
    await tester.tap(find.text('Atualizar'));
    await tester.pumpAndSettle();
    expect(find.text('Não consegui baixar essa lista'), findsOneWidget);
    expect(storage.playlist!.channels, sampleChannels);
  });

  testWidgets('Limpar histórico pede confirmação e apaga o progresso', (
    tester,
  ) async {
    final storage = await pumpLists(tester);
    await tester.scrollUntilVisible(find.text('Limpar histórico'), 200);
    await tester.tap(find.text('Limpar histórico'));
    await tester.pumpAndSettle();
    expect(find.text('Apagar o histórico de filmes e séries?'), findsOneWidget);
    await tester.tap(find.text('Apagar'));
    await tester.pumpAndSettle();
    expect(storage.historySaves, 1);
    expect(storage.history.entries, isEmpty);
  });

  testWidgets('Listas mostra Xtream sem a senha', (tester) async {
    final storage = MemoryStorage()
      ..playlist = SavedPlaylist(
        source: 'http://s:8080',
        channels: sampleChannels,
        updatedAt: DateTime(2026, 11, 26, 9, 10),
        xtream: const XtreamLogin(
          server: 'http://s:8080',
          username: 'u',
          password: 'segredo',
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageProvider.overrideWith((ref) async => storage)],
        child: const BboxApp(home: Scaffold(body: ListsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Xtream: s:8080 · u'), findsOneWidget);
    expect(find.textContaining('segredo'), findsNothing);
    expect(find.text('Atualizar'), findsOneWidget);
  });

  testWidgets('diálogo do guia não mostra a senha do Xtream', (tester) async {
    const x = XtreamLogin(
      server: 'http://s:8080',
      username: 'u',
      password: 'segredo',
    );
    final storage = MemoryStorage()
      ..playlist = SavedPlaylist(
        source: 'http://s:8080',
        channels: sampleChannels,
        updatedAt: DateTime(2026),
        xtream: x,
        epgUrl: x.epgUrl,
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageProvider.overrideWith((ref) async => storage)],
        child: const BboxApp(home: Scaffold(body: SizedBox())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await ProviderScope.containerOf(
        tester.element(find.byType(SizedBox).first),
      ).read(playlistProvider.future);
    });
    showEpgSettingsDialog(tester.element(find.byType(SizedBox).first));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text.contains('segredo'), isFalse);
    expect(find.textContaining('segredo'), findsNothing);
  });
}
