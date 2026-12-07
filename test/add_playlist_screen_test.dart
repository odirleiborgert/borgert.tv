import 'package:bbox/app/home_gate.dart';
import 'package:bbox/app/profile_providers.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/app/ui_scale.dart';
import 'package:bbox/core/playlist_loader.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/xtream.dart';
import 'package:bbox/features/home/home_screen.dart';
import 'package:bbox/features/live/live_screen.dart';
import 'package:bbox/features/onboarding/add_playlist_screen.dart';
import 'package:bbox/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'dart:convert';

import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'fakes.dart';

Future<void> openAdd(WidgetTester tester) async {
  await tester.tap(find.text('Adicionar lista de canais'));
  await tester.pumpAndSettle();
}

Widget app(MemoryStorage storage, http.Client client) => ProviderScope(
  overrides: [
    storageProvider.overrideWith((ref) async => storage),
    profileStoreProvider.overrideWith((ref) async => MemoryProfileStore()),
    playlistLoaderProvider.overrideWithValue(PlaylistLoader(client)),
  ],
  child: const BboxApp(home: HomeGate()),
);

void main() {
  testWidgets('boas-vindas → tela de adicionar canais', (tester) async {
    await tester.pumpWidget(
      app(MemoryStorage(), MockClient((_) async => http.Response('', 404))),
    );
    await tester.pumpAndSettle();
    await openAdd(tester);
    expect(find.byType(AddPlaylistScreen), findsOneWidget);
  });

  testWidgets('erro mostra mensagem e não salva', (tester) async {
    final storage = MemoryStorage();
    await tester.pumpWidget(
      app(storage, MockClient((_) async => http.Response('x', 404))),
    );
    await tester.pumpAndSettle();
    await openAdd(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Link da lista (M3U)'),
      'http://lista/x.m3u',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Não consegui baixar essa lista'), findsOneWidget);
    expect(await storage.loadPlaylist(), isNull);
    expect(find.byType(AddPlaylistScreen), findsOneWidget);
  });

  testWidgets('sucesso salva e vai para Ao vivo', (tester) async {
    final storage = MemoryStorage();
    await tester.pumpWidget(
      app(
        storage,
        MockClient(
          (_) async => http.Response(
            '#EXTINF:-1 group-title="G",Canal\nhttp://s/1\n',
            200,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openAdd(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Link da lista (M3U)'),
      'http://lista/x.m3u',
    );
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
        source: 's',
        channels: sampleChannels,
        updatedAt: DateTime(2026),
      );
    await tester.pumpWidget(
      app(storage, MockClient((_) async => http.Response('', 404))),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LiveScreen), findsOneWidget);
  });

  testWidgets('guia digitado é salvo com a lista', (tester) async {
    final storage = MemoryStorage();
    await tester.pumpWidget(
      app(
        storage,
        MockClient(
          (_) async => http.Response(
            '#EXTM3U url-tvg="http://da-lista/g.xml"\n#EXTINF:-1,Canal\nhttp://s/1\n',
            200,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openAdd(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Link da lista (M3U)'),
      'http://lista/x.m3u',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Guia de programação (XMLTV, opcional)'),
      'http://meu/guia.xml',
    );
    await tester.tap(find.text('Adicionar lista'));
    await tester.pumpAndSettle();
    expect(storage.playlist!.epgUrl, 'http://meu/guia.xml');
  });

  testWidgets('sem guia digitado usa o da lista', (tester) async {
    final storage = MemoryStorage();
    await tester.pumpWidget(
      app(
        storage,
        MockClient(
          (_) async => http.Response(
            '#EXTM3U url-tvg="http://da-lista/g.xml"\n#EXTINF:-1,Canal\nhttp://s/1\n',
            200,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openAdd(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Link da lista (M3U)'),
      'http://lista/x.m3u',
    );
    await tester.tap(find.text('Adicionar lista'));
    await tester.pumpAndSettle();
    expect(storage.playlist!.epgUrl, 'http://da-lista/g.xml');
  });

  test('setEpgUrl grava o endereço', () async {
    final storage = MemoryStorage()
      ..playlist = SavedPlaylist(
        source: 's',
        channels: sampleChannels,
        updatedAt: DateTime(2026),
      );
    final c = ProviderContainer(
      overrides: [storageProvider.overrideWith((ref) async => storage)],
    );
    addTearDown(c.dispose);
    await c.read(playlistProvider.future);
    await c.read(playlistProvider.notifier).setEpgUrl('http://novo/guia.xml');
    expect(storage.playlist!.epgUrl, 'http://novo/guia.xml');
    expect(c.read(playlistProvider).value!.epgUrl, 'http://novo/guia.xml');
  });

  testWidgets('lista de filmes e séries: sem campo de guia, salva como vod', (
    tester,
  ) async {
    final storage = MemoryStorage();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWith((ref) async => storage),
          profileStoreProvider.overrideWith(
            (ref) async => MemoryProfileStore(),
          ),
          playlistLoaderProvider.overrideWithValue(
            PlaylistLoader(
              MockClient(
                (_) async =>
                    http.Response('#EXTINF:-1,Sintel\nhttp://s.mkv\n', 200),
              ),
            ),
          ),
        ],
        child: const BboxApp(home: AddPlaylistScreen(kind: PlaylistKind.vod)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lista de filmes e séries'), findsOneWidget);
    expect(
      find.widgetWithText(TextField, 'Guia de programação (XMLTV, opcional)'),
      findsNothing,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Link da lista (M3U)'),
      'http://lista/vod.m3u',
    );
    await tester.tap(find.text('Adicionar lista'));
    await tester.pumpAndSettle();
    expect(storage.vod!.channels.single.name, 'Sintel');
    expect(storage.playlist, isNull);
  });

  testWidgets('popOnDone fecha a tela ao concluir', (tester) async {
    final storage = MemoryStorage();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWith((ref) async => storage),
          profileStoreProvider.overrideWith(
            (ref) async => MemoryProfileStore(),
          ),
          playlistLoaderProvider.overrideWithValue(
            PlaylistLoader(
              MockClient(
                (_) async => http.Response('#EXTINF:-1,A\nhttp://a\n', 200),
              ),
            ),
          ),
        ],
        child: BboxApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const AddPlaylistScreen(
                      kind: PlaylistKind.vod,
                      popOnDone: true,
                    ),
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
    await tester.enterText(
      find.widgetWithText(TextField, 'Link da lista (M3U)'),
      'http://lista/vod.m3u',
    );
    await tester.tap(find.text('Adicionar lista'));
    await tester.pumpAndSettle();
    expect(find.byType(AddPlaylistScreen), findsNothing);
    expect(find.text('abrir'), findsOneWidget);
  });

  group('login Xtream', () {
    Widget xApp(MemoryStorage storage, {int auth = 1}) => ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        profileStoreProvider.overrideWith((ref) async => MemoryProfileStore()),
        xtreamClientProvider.overrideWithValue(
          XtreamClient(
            MockClient((req) async {
              final a = req.url.queryParameters['action'] ?? '';
              final Object body = switch (a) {
                '' => {
                  'user_info': {'auth': auth},
                },
                'get_live_streams' => [
                  {'name': 'Canal X', 'stream_id': 1},
                ],
                _ => const [],
              };
              return http.Response(jsonEncode(body), 200);
            }),
          ),
        ),
      ],
      child: const BboxApp(home: HomeGate()),
    );

    Future<void> fill(WidgetTester tester) async {
      await openAdd(tester);
      await tester.tap(find.text('Login Xtream'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextField, 'Link da lista (M3U)'),
        findsNothing,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Servidor'),
        'tv.com:8080',
      );
      await tester.enterText(find.widgetWithText(TextField, 'Usuário'), 'u');
      await tester.enterText(
        find.widgetWithText(TextField, 'Senha'),
        'segredo',
      );
      await tester.pump();
      final senha = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Senha'),
      );
      expect(senha.obscureText, isTrue);
      await tester.ensureVisible(find.text('Entrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entrar'));
      await tester.pumpAndSettle();
    }

    testWidgets('login Xtream adiciona canais', (tester) async {
      final storage = MemoryStorage();
      await tester.pumpWidget(xApp(storage));
      await tester.pumpAndSettle();
      await fill(tester);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(storage.playlist!.xtream!.server, 'http://tv.com:8080');
      expect(storage.playlist!.channels.single.name, 'Canal X');
      expect(storage.vod!.xtream, isNotNull);
    });

    testWidgets('erro de senha aparece e não salva', (tester) async {
      final storage = MemoryStorage();
      await tester.pumpWidget(xApp(storage, auth: 0));
      await tester.pumpAndSettle();
      await fill(tester);
      expect(find.text('Usuário ou senha incorretos'), findsOneWidget);
      expect(find.byType(AddPlaylistScreen), findsOneWidget);
      expect(storage.playlist, isNull);
    });

    testWidgets('voltar para Link M3U mostra o campo do link', (tester) async {
      await tester.pumpWidget(xApp(MemoryStorage()));
      await tester.pumpAndSettle();
      await openAdd(tester);
      await tester.tap(find.text('Login Xtream'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Link M3U'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextField, 'Link da lista (M3U)'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextField, 'Senha'), findsNothing);
    });
  });

  testWidgets('trocar o modo pelo controle mantém o foco no botão', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(MemoryStorage(), MockClient((_) async => http.Response('', 404))),
    );
    await tester.pumpAndSettle();
    await openAdd(tester);
    final xtream = find.ancestor(
      of: find.text('Login Xtream'),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    Focus.of(tester.element(find.text('Login Xtream'))).requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Servidor'), findsOneWidget);
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(focused, isNotNull);
    expect(
      find
              .descendant(
                of: xtream,
                matching: find.byElementPredicate((e) => e == focused),
              )
              .evaluate()
              .isNotEmpty ||
          find
              .ancestor(
                of: find.text('Login Xtream'),
                matching: find.byElementPredicate((e) => e == focused),
              )
              .evaluate()
              .isNotEmpty,
      isTrue,
    );
  });

  group('TV: teclado flutua por cima do campo', () {
    Future<(MemoryStorage, List<Uri>)> pumpTv(WidgetTester tester) async {
      final storage = MemoryStorage();
      final asked = <Uri>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageProvider.overrideWith((ref) async => storage),
            profileStoreProvider.overrideWith(
              (ref) async => MemoryProfileStore(),
            ),
            playlistLoaderProvider.overrideWithValue(
              PlaylistLoader(
                MockClient((r) async {
                  asked.add(r.url);
                  return http.Response('x', 404);
                }),
              ),
            ),
          ],
          child: MaterialApp(
            home: UiScaleScope(
              // Falcon Prime: TV que desenha em 960×540.
              scale: UiScale.resolve(width: 960, tvDevice: true),
              child: const AddPlaylistScreen(kind: PlaylistKind.shows),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return (storage, asked);
    }

    testWidgets('o texto digitado aparece na faixa do topo', (tester) async {
      await pumpTv(tester);
      final field = find.widgetWithText(TextField, 'Link da lista (M3U)');
      await tester.enterText(field, 'https://servidor/shows.m3u8');
      await tester.pump();
      expect(find.byType(TypingBanner), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TypingBanner),
          matching: find.text('https://servidor/shows.m3u8'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('✓ do teclado vai para Adicionar lista sem enviar', (
      tester,
    ) async {
      final (_, asked) = await pumpTv(tester);
      final field = find.widgetWithText(TextField, 'Link da lista (M3U)');
      await tester.enterText(field, 'https://servidor/shows.m3u8');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(asked, isEmpty);
      expect(find.byType(TypingBanner), findsNothing);
      final focused = FocusManager.instance.primaryFocus!;
      expect(focused.debugLabel, 'adicionar-lista');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(asked.single.toString(), 'https://servidor/shows.m3u8');
      expect(find.text('Não consegui baixar essa lista'), findsOneWidget);
    });
  });
}
