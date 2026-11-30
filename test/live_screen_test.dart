import 'package:bbox/app/epg_provider.dart';
import 'package:bbox/app/home_gate.dart';
import 'package:bbox/app/profile_providers.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/features/live/live_preview.dart';
import 'package:bbox/features/epg/guide_grid_screen.dart';
import 'package:bbox/features/epg/schedule_panel.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/channel_prefs.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/vod/favorites.dart';
import 'package:bbox/features/live/channel_search_screen.dart';
import 'package:bbox/features/player/player_screen.dart';
import 'package:bbox/features/live/channel_logo.dart';
import 'package:bbox/features/live/live_screen.dart';
import 'package:bbox/main.dart';
import 'package:bbox/widgets/focusable_tile.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'epg_ui_helpers.dart';
import 'fakes.dart';

/// Texto(s) dentro do widget que está com o foco agora.
String focusedText() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return '';
  final texts = <String>[];
  void visit(Element e) {
    final w = e.widget;
    if (w is Text && w.data != null) texts.add(w.data!);
    e.visitChildren(visit);
  }

  (ctx as Element).visitChildren(visit);
  return texts.join(' ');
}

final opened = <(List<Channel>, int)>[];

Future<MemoryStorage> pumpLive(
  WidgetTester tester, {
  String? last,
  Favorites favorites = Favorites.empty,
  RecentChannels recents = RecentChannels.empty,
  List<Channel> channels = sampleChannels,
}) async {
  opened.clear();
  final storage = MemoryStorage()
    ..channelFavorites = favorites
    ..recentChannels = recents
    ..playlist = SavedPlaylist(
      source: 's',
      channels: channels,
      updatedAt: DateTime(2026),
    )
    ..lastChannelUrl = last;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        playChannelsProvider.overrideWithValue(
          (context, list, i) async => opened.add((list, i)),
        ),
      ],
      child: const BboxApp(home: LiveScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return storage;
}

Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  test('groupsOf: Todos, Recentes e Favoritos no topo; resto de A a Z', () {
    const chs = [
      Channel(number: 1, name: 'a', url: 'u1', group: 'Variedades'),
      Channel(number: 2, name: 'b', url: 'u2', group: 'Esportes'),
      Channel(number: 3, name: 'c', url: 'u3', group: 'Ação'),
      Channel(number: 4, name: 'd', url: 'u4', group: 'esportes 2'),
    ];
    expect(groupsOf(chs), [
      'Todos',
      'Ação',
      'Esportes',
      'esportes 2',
      'Variedades',
    ]);
    expect(groupsOf(chs, favorites: true, recents: true).take(3), [
      'Todos',
      'Recentes',
      '★ Favoritos',
    ]);
  });

  test('sortByName: A a Z sem acento/caixa e números em ordem natural', () {
    Channel c(String n) => Channel(number: 0, name: n, url: n, group: 'G');
    final sorted = sortByName([
      c('Premiere 10'),
      c('band'),
      c('Premiere 2'),
      c('Árvore TV'),
      c('Zoo'),
    ]);
    expect(sorted.map((e) => e.name), [
      'Árvore TV',
      'band',
      'Premiere 2',
      'Premiere 10',
      'Zoo',
    ]);
  });

  testWidgets('mostra categorias e canais', (tester) async {
    await pumpLive(tester);
    for (final t in [
      'Todos',
      'Esportes',
      'Notícias',
      'Esporte 1',
      'Jornal',
      'Esporte 2',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
  });

  testWidgets('foco inicial no primeiro canal e ↓ desce', (tester) async {
    await pumpLive(tester);
    expect(focusedText(), contains('Esporte 1'));
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedText(), contains('Jornal'));
  });

  testWidgets('foco inicial no último canal assistido', (tester) async {
    await pumpLive(tester, last: 'http://e2');
    expect(focusedText(), contains('Esporte 2'));
  });

  testWidgets('← vai para a categoria aberta, ↓ volta aos canais', (
    tester,
  ) async {
    await pumpLive(tester);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedText(), contains('Todos'));
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedText(), contains('Esporte 1'));
  });

  testWidgets('faixa de categorias: → troca de categoria e filtra a lista', (
    tester,
  ) async {
    await pumpLive(tester);
    await press(tester, LogicalKeyboardKey.arrowUp); // topo da lista → faixa
    expect(focusedText(), contains('Todos'));
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedText(), contains('Esportes'));
    expect(find.text('Jornal'), findsNothing);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.arrowLeft); // ponta: fica em Todos
    expect(focusedText(), contains('Todos'));
  });

  testWidgets('selecionar categoria filtra os canais', (tester) async {
    await pumpLive(tester);
    await tester.tap(find.text('Notícias'));
    await tester.pumpAndSettle();
    expect(find.text('Jornal'), findsOneWidget);
    expect(find.text('Esporte 1'), findsNothing);
  });

  testWidgets('categoria lista de A a Z; Todos segue a numeração', (
    tester,
  ) async {
    const chs = [
      Channel(number: 1, name: 'SporTV', url: 'u1', group: 'Esportes'),
      Channel(number: 2, name: 'Band Sports', url: 'u2', group: 'Esportes'),
      Channel(number: 3, name: 'ESPN', url: 'u3', group: 'Esportes'),
    ];
    await pumpLive(tester, channels: chs);
    double y(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(y('SporTV'), lessThan(y('Band Sports')), reason: 'Todos: numeração');
    await tester.tap(find.text('Esportes'));
    await tester.pumpAndSettle();
    expect(y('Band Sports'), lessThan(y('ESPN')));
    expect(y('ESPN'), lessThan(y('SporTV')));
    // O zapping no player segue a ordem da tela.
    await tester.tap(find.text('ESPN'));
    await tester.pumpAndSettle();
    expect(opened.single.$1.map((c) => c.name), [
      'Band Sports',
      'ESPN',
      'SporTV',
    ]);
    expect(opened.single.$2, 1);
  });

  testWidgets('logo que falha mostra a inicial', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: ChannelLogo(channel: sampleChannels[1])),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    expect(find.text('J'), findsOneWidget);
  });

  /// Ao vivo dentro das abas (lupa e Guia ficam na barra do topo).
  Future<void> pumpShellWithGuide(WidgetTester tester) async {
    final storage = MemoryStorage()
      ..playlist = SavedPlaylist(
        source: 's',
        channels: sampleChannels,
        updatedAt: DateTime(2026),
        epgUrl: 'http://g/e.xml',
      )
      ..epg = sampleGuide();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWith((ref) async => storage),
          profileStoreProvider.overrideWith(
            (ref) async => MemoryProfileStore(),
          ),
          tmdbTokenProvider.overrideWithValue(''),
          clockProvider.overrideWithValue(() => epgNow),
          playChannelsProvider.overrideWithValue(
            (context, list, i) async => opened.add((list, i)),
          ),
        ],
        child: const BboxApp(home: HomeGate()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpLiveWithGuide(WidgetTester tester) async {
    final storage = MemoryStorage()
      ..playlist = SavedPlaylist(
        source: 's',
        channels: sampleChannels,
        updatedAt: DateTime(2026),
        epgUrl: 'http://g/e.xml',
      )
      ..epg = sampleGuide();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWith((ref) async => storage),
          clockProvider.overrideWithValue(() => epgNow),
        ],
        child: const BboxApp(home: LiveScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('linha do canal mostra o programa atual', (tester) async {
    await pumpLiveWithGuide(tester);
    expect(find.text('Jornal da Band'), findsOneWidget);
    // Canal sem dados no guia: a linha mostra só o nome.
    expect(find.text('Sem programação'), findsNothing);
    expect(find.textContaining('a seguir'), findsNothing);
  });

  testWidgets('G abre a programação do canal focado', (tester) async {
    await pumpLiveWithGuide(tester);
    await press(tester, LogicalKeyboardKey.keyG);
    expect(find.byType(SchedulePanel), findsOneWidget);
    expect(find.text('AO VIVO'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(SchedulePanel), findsNothing);
  });

  testWidgets('botão Guia abre a grade e dela as configurações', (
    tester,
  ) async {
    await pumpShellWithGuide(tester);
    await tester.tap(find.text('Guia'));
    await tester.pumpAndSettle();
    expect(find.byType(GuideGridScreen), findsOneWidget);
    await tester.tap(find.text('Configurar guia'));
    await tester.pumpAndSettle();
    expect(find.text('Guia de programação'), findsWidgets);
    expect(find.text('http://g/e.xml'), findsOneWidget);
  });

  testWidgets(
    'grade: OK no programa no ar abre o canal; futuro mostra o detalhe',
    (tester) async {
      await pumpShellWithGuide(tester);
      await tester.tap(find.text('Guia'));
      await tester.pumpAndSettle();
      // Só o canal com guia aparece; o programa no ar (20:30) tem o cursor.
      expect(find.text('Jornal da Band'), findsOneWidget);
      expect(find.text('Futebol'), findsOneWidget);
      expect(find.text('20:00–21:00'), findsOneWidget);
      opened.clear();
      await press(tester, LogicalKeyboardKey.enter);
      expect(opened.single.$1.single.url, 'http://e1');

      await press(tester, LogicalKeyboardKey.arrowRight);
      await press(tester, LogicalKeyboardKey.enter);
      expect(find.text('Assistir canal'), findsOneWidget);
      expect(find.textContaining('21:00–23:00'), findsWidgets);
      await tester.tap(find.text('Fechar'));
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.arrowLeft);
      opened.clear();
      await press(tester, LogicalKeyboardKey.enter);
      expect(opened, hasLength(1));
    },
  );

  testWidgets('diálogo do guia: seta para baixo sai do campo', (tester) async {
    await pumpShellWithGuide(tester);
    await tester.tap(find.text('Guia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configurar guia'));
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.context?.widget is EditableText ||
          focusedText().isEmpty,
      isTrue,
    );
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(
      focusedText(),
      anyOf('Cancelar', 'Atualizar agora', 'Salvar e atualizar'),
    );
  });

  testWidgets(
    'S favorita o canal focado; categoria Favoritos aparece e filtra',
    (tester) async {
      final storage = await pumpLive(tester);
      expect(find.text('★ Favoritos'), findsNothing);
      await press(tester, LogicalKeyboardKey.keyS); // foco no Esporte 1
      expect(storage.channelFavorites.keys, [channelKey(sampleChannels[0])]);
      expect(find.text('★ Favoritos'), findsOneWidget);
      expect(find.text('★'), findsOneWidget);
      await tester.tap(find.text('★ Favoritos'));
      await tester.pumpAndSettle();
      expect(find.text('Jornal'), findsNothing);
      await tester.tap(find.text('Esporte 1'));
      await tester.pumpAndSettle();
      expect(opened.single.$1.map((c) => c.name), [
        'Esporte 1',
      ], reason: 'player só com favoritos');
    },
  );

  testWidgets('desmarcar o último favorito volta para Todos', (tester) async {
    await pumpLive(
      tester,
      favorites: Favorites.empty.toggle(channelKey(sampleChannels[1])),
    );
    await tester.tap(find.text('★ Favoritos'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Jornal'));
    await tester.pumpAndSettle();
    expect(find.text('★ Favoritos'), findsNothing);
    expect(find.text('Esporte 2'), findsOneWidget, reason: 'voltou a Todos');
  });

  testWidgets('Recentes aparece com os assistidos, mais recente primeiro', (
    tester,
  ) async {
    await pumpLive(
      tester,
      recents: RecentChannels.empty
          .touch(channelKey(sampleChannels[0]))
          .touch(channelKey(sampleChannels[2])),
    );
    await tester.tap(find.text('Recentes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Esporte 2'));
    await tester.pumpAndSettle();
    expect(opened.single.$1.map((c) => c.name), ['Esporte 2', 'Esporte 1']);
  });

  testWidgets('número: 3 abre o canal 3 depois de 1,5 s; inexistente avisa', (
    tester,
  ) async {
    await pumpLive(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.pump();
    expect(find.text('3'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
    expect(opened.single.$1[opened.single.$2].name, 'Esporte 2');
    opened.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit9);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit9);
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump();
    expect(find.text('Canal 99 não existe'), findsOneWidget);
    expect(opened, isEmpty);
  });

  testWidgets(
    'Ctrl+F abre a busca; filtra; Enter abre; S no campo não favorita',
    (tester) async {
      final storage = await pumpLive(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.byType(ChannelSearchScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'esporte');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pump();
      expect(storage.channelFavorites.keys, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(opened.single.$1.map((c) => c.name), ['Esporte 1', 'Esporte 2']);
    },
  );

  testWidgets('busca: ↑ no campo foca o Voltar e OK fecha', (tester) async {
    await pumpShellWithGuide(tester);
    await tester.tap(find.byTooltip('Buscar canais'));
    await tester.pumpAndSettle();
    expect(find.byType(ChannelSearchScreen), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    final back = find.ancestor(
      of: find.byIcon(Icons.arrow_back),
      matching: find.byType(Focus),
    );
    expect(
      tester.widgetList<Focus>(back).any((f) => f.focusNode?.hasFocus ?? false),
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(ChannelSearchScreen), findsNothing);
  });

  testWidgets('lupa abre a busca', (tester) async {
    await pumpShellWithGuide(tester);
    await tester.tap(find.byTooltip('Buscar canais'));
    await tester.pumpAndSettle();
    expect(find.text('Buscar canais'), findsOneWidget);
  });

  testWidgets('número + Enter: confirma na hora e abre um só', (tester) async {
    await pumpLive(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(opened.length, 1);
    expect(opened.single.$1[opened.single.$2].name, 'Jornal');
  });

  testWidgets(
    'número digitado e depois abre outra tela: o número é cancelado',
    (tester) async {
      // A lupa fica na barra das abas: o Ao vivo não sabe que ela abriu.
      await pumpShellWithGuide(tester);
      opened.clear();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.pump();
      await tester.tap(find.byTooltip('Buscar canais'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
    },
  );

  testWidgets(
    'depois de voltar a Todos, favoritar outro canal não pula para Favoritos',
    (tester) async {
      await pumpLive(
        tester,
        favorites: Favorites.empty.toggle(channelKey(sampleChannels[1])),
      );
      await tester.tap(find.text('★ Favoritos'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Jornal'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Esporte 2'));
      await tester.pumpAndSettle();
      expect(
        find.text('Esporte 1'),
        findsOneWidget,
        reason: 'continua em Todos',
      );
      expect(find.text('Jornal'), findsOneWidget);
    },
  );

  testWidgets('S com foco nas categorias não favorita nada', (tester) async {
    final storage = await pumpLive(tester);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.keyS);
    expect(storage.channelFavorites.keys, isEmpty);
  });

  group('navegação pelo controle', () {
    testWidgets('OK numa categoria entra na lista de canais', (tester) async {
      await pumpLive(tester);
      await press(tester, LogicalKeyboardKey.arrowLeft); // Todos
      await press(tester, LogicalKeyboardKey.arrowRight); // Esportes
      expect(focusedText(), contains('Esportes'));
      await press(tester, LogicalKeyboardKey.enter); // entra na lista
      expect(focusedText(), contains('Esporte 1'));
    });

    testWidgets('↑ no topo da lista vai às categorias e depois à barra', (
      tester,
    ) async {
      final bar = FocusNode(debugLabel: 'barra');
      addTearDown(bar.dispose);
      final storage = MemoryStorage()
        ..playlist = SavedPlaylist(
          source: 's',
          channels: sampleChannels,
          updatedAt: DateTime(2026),
        );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageProvider.overrideWith((ref) async => storage),
            playChannelsProvider.overrideWithValue((context, list, i) async {}),
          ],
          child: BboxApp(
            home: Column(
              children: [
                FilledButton(
                  focusNode: bar,
                  onPressed: () {},
                  child: const Text('barra'),
                ),
                Expanded(child: LiveScreen(upTarget: bar)),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(focusedText(), contains('Esporte 1'));
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedText(), contains('Todos'));
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(bar.hasFocus, isTrue);
    });

    testWidgets('↑ nas categorias sobe para a barra', (tester) async {
      final bar = FocusNode(debugLabel: 'barra');
      addTearDown(bar.dispose);
      final storage = MemoryStorage()
        ..playlist = SavedPlaylist(
          source: 's',
          channels: sampleChannels,
          updatedAt: DateTime(2026),
        );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageProvider.overrideWith((ref) async => storage),
            playChannelsProvider.overrideWithValue((context, list, i) async {}),
          ],
          child: BboxApp(
            home: Column(
              children: [
                FilledButton(
                  focusNode: bar,
                  onPressed: () {},
                  child: const Text('barra'),
                ),
                Expanded(child: LiveScreen(upTarget: bar)),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.arrowLeft); // Todos
      expect(focusedText(), contains('Todos'));
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(bar.hasFocus, isTrue);
    });
  });

  testWidgets('em Favoritos, S duas vezes tira os dois canais focados', (
    tester,
  ) async {
    final storage = await pumpLive(
      tester,
      favorites: Favorites.empty
          .toggle(channelKey(sampleChannels[2]))
          .toggle(channelKey(sampleChannels[0])),
    );
    await tester.tap(find.text('★ Favoritos'));
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.keyS);
    await press(tester, LogicalKeyboardKey.keyS);
    expect(storage.channelFavorites.keys, isEmpty);
  });

  group('lista e prévia', () {
    Future<void> pumpWide(
      WidgetTester tester, {
      bool pushPlayer = false,
    }) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final storage = MemoryStorage()
        ..playlist = SavedPlaylist(
          source: 's',
          channels: sampleChannels,
          updatedAt: DateTime(2026),
        );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageProvider.overrideWith((ref) async => storage),
            livePreviewVideoProvider.overrideWithValue(
              (c, _) => Text('vídeo ${c.name}'),
            ),
            playChannelsProvider.overrideWithValue(
              (context, list, i) => pushPlayer
                  ? Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const Scaffold(body: Text('player')),
                      ),
                    )
                  : Future.value(),
            ),
          ],
          child: const BboxApp(home: LiveScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    LivePreview preview(WidgetTester tester) =>
        tester.widget<LivePreview>(find.byType(LivePreview));

    testWidgets('categorias com contagem, Todos no topo e A a Z', (
      tester,
    ) async {
      await pumpWide(tester);
      double x(String t) => tester.getTopLeft(find.text(t).first).dx;
      expect(x('Todos'), lessThan(x('Esportes')));
      expect(x('Esportes'), lessThan(x('Notícias')));
      Finder countIn(String g) => find.descendant(
        of: find.ancestor(
          of: find.text(g),
          matching: find.byType(FocusableTile),
        ),
        matching: find.byType(Text),
      );
      String texts(String g) =>
          [for (final e in countIn(g).evaluate()) (e.widget as Text).data]
              .join(' ');
      expect(texts('Esportes'), 'Esportes 2');
      expect(texts('Notícias'), 'Notícias 1');
      expect(texts('Todos'), 'Todos 3');
    });

    testWidgets('canal focado aparece na prévia e acompanha o foco', (
      tester,
    ) async {
      await pumpWide(tester);
      expect(preview(tester).channel!.name, 'Esporte 1');
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(preview(tester).channel!.name, 'Jornal');
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('vídeo Jornal'), findsOneWidget);
    });

    testWidgets('trocar de categoria: prévia mostra canal da categoria', (
      tester,
    ) async {
      await pumpWide(tester);
      await tester.tap(find.text('Notícias'));
      await tester.pumpAndSettle();
      expect(preview(tester).channel!.name, 'Jornal');
    });

    testWidgets('abrir o canal tira a prévia', (tester) async {
      await pumpWide(tester, pushPlayer: true);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('vídeo Esporte 1'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.enter);
      expect(find.text('player'), findsOneWidget);
      expect(find.text('vídeo Esporte 1', skipOffstage: false), findsNothing);
    });

    testWidgets('sem prévia em largura estreita', (tester) async {
      await pumpLive(tester);
      expect(find.byType(LivePreview), findsNothing);
    });
  });

  testWidgets('abrir o canal espera a prévia parar antes do player', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final order = <String>[];
    final storage = MemoryStorage()
      ..playlist = SavedPlaylist(
        source: 's',
        channels: sampleChannels,
        updatedAt: DateTime(2026),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWith((ref) async => storage),
          livePreviewVideoProvider.overrideWithValue(
            (c, _) => _StopRecorder(order: order),
          ),
          playChannelsProvider.overrideWithValue((context, list, i) async {
            order.add('player');
          }),
        ],
        child: const BboxApp(home: LiveScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(order, ['prévia tocando']);
    await press(tester, LogicalKeyboardKey.enter);
    expect(order, ['prévia tocando', 'prévia parou', 'player']);
  });
}

/// Vídeo falso que se registra como prévia ativa e demora para parar.
class _StopRecorder extends ConsumerStatefulWidget {
  const _StopRecorder({required this.order});
  final List<String> order;
  @override
  ConsumerState<_StopRecorder> createState() => _StopRecorderState();
}

class _StopRecorderState extends ConsumerState<_StopRecorder> {
  late final ActivePreview _active = ref.read(activePreviewProvider);

  Future<void> _stop() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    widget.order.add('prévia parou');
  }

  @override
  void initState() {
    super.initState();
    widget.order.add('prévia tocando');
    _active.register(_stop);
  }

  @override
  void dispose() {
    _active.unregister(_stop);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Text('vídeo');
}
