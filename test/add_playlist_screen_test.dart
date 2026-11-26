import 'package:bbox/app/home_gate.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/core/playlist_loader.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/live/live_screen.dart';
import 'package:bbox/features/onboarding/add_playlist_screen.dart';
import 'package:bbox/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

Widget app(MemoryStorage storage, http.Client client) => ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        playlistLoaderProvider.overrideWithValue(PlaylistLoader(client)),
      ],
      child: const BboxApp(home: HomeGate()),
    );

void main() {
  testWidgets('sem lista salva → tela de adicionar', (tester) async {
    await tester.pumpWidget(app(MemoryStorage(), MockClient((_) async => http.Response('', 404))));
    await tester.pumpAndSettle();
    expect(find.byType(AddPlaylistScreen), findsOneWidget);
  });

  testWidgets('erro mostra mensagem e não salva', (tester) async {
    final storage = MemoryStorage();
    await tester.pumpWidget(app(storage, MockClient((_) async => http.Response('x', 404))));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Link da lista (M3U)'), 'http://lista/x.m3u');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Não consegui baixar essa lista'), findsOneWidget);
    expect(await storage.loadPlaylist(), isNull);
    expect(find.byType(AddPlaylistScreen), findsOneWidget);
  });

  testWidgets('sucesso salva e vai para Ao vivo', (tester) async {
    final storage = MemoryStorage();
    await tester.pumpWidget(app(
        storage,
        MockClient((_) async =>
            http.Response('#EXTINF:-1 group-title="G",Canal\nhttp://s/1\n', 200))));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Link da lista (M3U)'), 'http://lista/x.m3u');
    await tester.tap(find.text('Adicionar lista'));
    await tester.pumpAndSettle();
    expect(find.byType(LiveScreen), findsOneWidget);
    final saved = await storage.loadPlaylist();
    expect(saved!.source, 'http://lista/x.m3u');
    expect(saved.channels.single.name, 'Canal');
  });

  testWidgets('lista já salva → abre direto Ao vivo', (tester) async {
    final storage = MemoryStorage()
      ..playlist = SavedPlaylist(
          source: 's', channels: sampleChannels, updatedAt: DateTime(2026));
    await tester.pumpWidget(app(storage, MockClient((_) async => http.Response('', 404))));
    await tester.pumpAndSettle();
    expect(find.byType(LiveScreen), findsOneWidget);
  });

  testWidgets('guia digitado é salvo com a lista', (tester) async {
    final storage = MemoryStorage();
    await tester.pumpWidget(app(
        storage,
        MockClient((_) async => http.Response(
            '#EXTM3U url-tvg="http://da-lista/g.xml"\n#EXTINF:-1,Canal\nhttp://s/1\n', 200))));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Link da lista (M3U)'), 'http://lista/x.m3u');
    await tester.enterText(
        find.widgetWithText(TextField, 'Guia de programação (XMLTV, opcional)'), 'http://meu/guia.xml');
    await tester.tap(find.text('Adicionar lista'));
    await tester.pumpAndSettle();
    expect(storage.playlist!.epgUrl, 'http://meu/guia.xml');
  });

  testWidgets('sem guia digitado usa o da lista', (tester) async {
    final storage = MemoryStorage();
    await tester.pumpWidget(app(
        storage,
        MockClient((_) async => http.Response(
            '#EXTM3U url-tvg="http://da-lista/g.xml"\n#EXTINF:-1,Canal\nhttp://s/1\n', 200))));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Link da lista (M3U)'), 'http://lista/x.m3u');
    await tester.tap(find.text('Adicionar lista'));
    await tester.pumpAndSettle();
    expect(storage.playlist!.epgUrl, 'http://da-lista/g.xml');
  });

  test('setEpgUrl grava o endereço', () async {
    final storage = MemoryStorage()
      ..playlist = SavedPlaylist(source: 's', channels: sampleChannels, updatedAt: DateTime(2026));
    final c = ProviderContainer(overrides: [storageProvider.overrideWith((ref) async => storage)]);
    addTearDown(c.dispose);
    await c.read(playlistProvider.future);
    await c.read(playlistProvider.notifier).setEpgUrl('http://novo/guia.xml');
    expect(storage.playlist!.epgUrl, 'http://novo/guia.xml');
    expect(c.read(playlistProvider).value!.epgUrl, 'http://novo/guia.xml');
  });
}
