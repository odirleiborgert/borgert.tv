import 'dart:async';

import 'package:bbox/app/brand.dart';
import 'package:bbox/app/home_gate.dart';
import 'package:bbox/app/profile_providers.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/home/home_screen.dart';
import 'package:bbox/features/lists/lists_screen.dart';
import 'package:bbox/features/vod/search_screen.dart';
import 'package:bbox/features/live/channel_search_screen.dart';
import 'package:bbox/features/live/live_screen.dart';
import 'package:bbox/features/onboarding/welcome_screen.dart';
import 'package:bbox/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'focus_helpers.dart';

Future<void> pumpHome(WidgetTester tester, MemoryStorage storage) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        profileStoreProvider.overrideWith((ref) async => MemoryProfileStore()),
        tmdbTokenProvider.overrideWithValue(''),
      ],
      child: const BboxApp(home: HomeGate()),
    ),
  );
  await tester.pumpAndSettle();
}

SavedPlaylist pl() => SavedPlaylist(
  source: 'http://l',
  channels: sampleChannels,
  updatedAt: DateTime(2026),
);

void main() {
  testWidgets('sem listas → boas-vindas', (tester) async {
    await pumpHome(tester, MemoryStorage());
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.text('Adicionar lista de canais'), findsOneWidget);
    expect(find.text('Adicionar lista de filmes e séries'), findsOneWidget);
  });

  testWidgets('com canais → abas e Ao vivo', (tester) async {
    await pumpHome(tester, MemoryStorage()..playlist = pl());
    for (final t in ['Ao vivo', 'Filmes', 'Séries', 'Esportes', 'Shows']) {
      expect(find.text(t), findsWidgets, reason: t);
    }
    // Ajustes é a engrenagem, não uma aba em texto.
    expect(find.text('Ajustes'), findsNothing);
    expect(find.byTooltip('Ajustes'), findsOneWidget);
    expect(find.byType(LiveScreen), findsOneWidget);
  });

  testWidgets('com filmes → abre no Início; Ao vivo pede lista de canais', (
    tester,
  ) async {
    await pumpHome(tester, MemoryStorage()..vod = pl());
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Início'), findsOneWidget);
    await tester.tap(liveTab());
    await tester.pumpAndSettle();
    expect(find.text('Adicione uma lista de canais'), findsOneWidget);
  });

  testWidgets('lista de filmes ainda lendo: abre o Início já com os canais', (
    tester,
  ) async {
    final slow = _SlowVodStorage()
      ..playlist = pl()
      ..vod = pl();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWith((ref) async => slow),
          profileStoreProvider.overrideWith(
            (ref) async => MemoryProfileStore(),
          ),
          tmdbTokenProvider.overrideWithValue(''),
        ],
        child: const BboxApp(home: HomeGate()),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Carregando filmes e séries…'), findsOneWidget);
    slow.release.complete();
    await tester.pumpAndSettle();
    expect(find.text('Carregando filmes e séries…'), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('Filmes sem lista de filmes pede a lista', (tester) async {
    await pumpHome(tester, MemoryStorage()..playlist = pl());
    await tester.tap(find.text('Filmes'));
    await tester.pumpAndSettle();
    expect(find.text('Adicione uma lista de filmes e séries'), findsOneWidget);
  });

  testWidgets('abas pelo controle: ↑ chega às abas, → e Enter trocam', (
    tester,
  ) async {
    await pumpHome(tester, MemoryStorage()..vod = pl());
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    expect(['Início', 'Ao vivo', 'Filmes', 'Séries'], contains(focusedText()));
    // anda até a engrenagem e entra: o foco vai para o menu dos Ajustes
    for (var i = 0; i < 8 && !onGear(); i++) {
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
    }
    expect(onGear(), isTrue);
    await pressKey(tester, LogicalKeyboardKey.enter);
    expect(find.byType(ListsScreen), findsOneWidget);
    expect(focusedText(), 'Minhas listas');
  });

  testWidgets('lupa no Início/Filmes/Séries; abre a busca e Esc volta', (
    tester,
  ) async {
    await pumpHome(
      tester,
      MemoryStorage()
        ..playlist = pl()
        ..vod = pl(),
    );
    await tester.tap(find.byTooltip('Buscar'));
    await tester.pumpAndSettle();
    expect(
      find.text('Buscar filmes e séries'),
      findsOneWidget,
      reason: 'Início',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(liveTab());
    await tester.pumpAndSettle();
    expect(find.byTooltip('Buscar'), findsNothing, reason: 'Ao vivo');
    await tester.tap(find.text('Filmes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Buscar'));
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsOneWidget);
    expect(find.text('Buscar filmes'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsNothing);
  });

  testWidgets('lupa alcançável pelo controle', (tester) async {
    await pumpHome(tester, MemoryStorage()..vod = pl());
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    for (var i = 0; i < 6 && focusedTooltip() != 'Buscar'; i++) {
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
    }
    expect(focusedTooltip(), 'Buscar');
    await pressKey(tester, LogicalKeyboardKey.enter);
    expect(find.byType(SearchScreen), findsOneWidget);
  });
  testWidgets('celular 400x800: barra cabe e a lupa aparece', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpHome(tester, MemoryStorage()..vod = pl());
    expect(tester.takeException(), isNull, reason: 'sem estouro');
    final lupa = find.byTooltip('Buscar');
    expect(lupa, findsOneWidget);
    final r = tester.getRect(lupa);
    expect(r.right, lessThanOrEqualTo(400));
  });

  testWidgets('celular: logotipo e botões em cima, abas na linha de baixo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpHome(tester, MemoryStorage()..vod = pl());
    final logo = tester.getRect(find.byType(BrandLogo));
    final lupa = tester.getRect(find.byTooltip('Buscar'));
    final inicio = tester.getRect(find.text('Início'));
    expect(logo.left, 16, reason: 'logotipo na margem do conteúdo');
    expect((lupa.center.dy - logo.center.dy).abs(), lessThan(4));
    expect(inicio.top, greaterThan(logo.bottom), reason: 'abas embaixo');
    expect(inicio.left, 16, reason: 'abas alinhadas com o logotipo');
    // Botões do destaque lado a lado, com o rótulo curto.
    final play = tester.getRect(find.text('Assistir').first);
    final info = tester.getRect(find.text('Info').first);
    expect((play.center.dy - info.center.dy).abs(), lessThan(2));
    expect(info.left, greaterThan(play.right));
  });

  testWidgets('Ao vivo no celular: sem espaço dobrado da barra de status', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);
    await pumpHome(tester, MemoryStorage()..playlist = pl());
    final ctx = tester.element(find.byType(LiveScreen));
    expect(MediaQuery.paddingOf(ctx).top, 0);
  });

  testWidgets('barra do topo no Ao vivo tem Buscar canais e Guia', (
    tester,
  ) async {
    await pumpHome(tester, MemoryStorage()..playlist = pl());
    expect(find.byTooltip('Buscar canais'), findsOneWidget);
    expect(find.text('Guia'), findsOneWidget);
    await tester.tap(find.byTooltip('Buscar canais'));
    await tester.pumpAndSettle();
    expect(find.byType(ChannelSearchScreen), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filmes'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Buscar canais'), findsNothing);
    expect(find.text('Guia'), findsNothing);
  });

  testWidgets('↓ da aba Ajustes cai no menu, não num botão', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpHome(
      tester,
      MemoryStorage()
        ..vod = pl()
        ..playlist = pl(),
    );
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    Focus.of(tester.element(find.byTooltip('Ajustes'))).requestFocus();
    await tester.pumpAndSettle();
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedText(), 'Minhas listas');
  });

  group('Ajustes pelo controle', () {
    Future<void> openSettings(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpHome(
        tester,
        MemoryStorage()
          ..vod = pl()
          ..playlist = pl(),
      );
      await tester.tap(find.byTooltip('Ajustes'));
      await tester.pumpAndSettle();
    }

    testWidgets('engrenagem fica à direita, depois da lupa', (tester) async {
      await openSettings(tester);
      final gear = tester.getCenter(find.byTooltip('Ajustes'));
      expect(gear.dx, greaterThan(tester.getCenter(find.text('Séries')).dx));
      expect(focusedText(), 'Minhas listas');
    });

    testWidgets('↑ no 1º item do menu sobe para a engrenagem', (tester) async {
      await openSettings(tester);
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      expect(onGear(), isTrue);
    });

    testWidgets('OK no menu entra pelo 1º item; Voltar volta ao menu', (
      tester,
    ) async {
      await openSettings(tester);
      for (var i = 0; i < 2; i++) {
        await pressKey(tester, LogicalKeyboardKey.arrowDown);
      }
      expect(focusedText(), 'Reprodução');
      await pressKey(tester, LogicalKeyboardKey.enter);
      expect(focusedText(), 'Desligado');
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      // Voltar (Esc; goBack/browserBack do controle seguem o mesmo caminho).
      await pressKey(tester, LogicalKeyboardKey.escape);
      expect(focusedText(), 'Reprodução');
      // Voltar no menu (o do sistema, sem tecla tratada): Início.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('→ no menu entra sempre pelo 1º item; ↑ no topo sobe', (
      tester,
    ) async {
      await openSettings(tester);
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedText(), 'Atualizar');
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      expect(onGear(), isTrue);
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedText(), 'Minhas listas');
    });
  });

  testWidgets('botões da barra ficam colados à direita', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpHome(
      tester,
      MemoryStorage()
        ..vod = pl()
        ..playlist = pl(),
    );
    await tester.tap(liveTab());
    await tester.pumpAndSettle();
    final guia = tester.getRect(find.text('Guia'));
    expect(guia.right, greaterThan(1280 - 120), reason: 'Guia à direita');
  });
  group('voltar do controle', () {
    late List<String> calls;
    setUp(() {
      calls = [];
      // Canal nativo sem resposta (fora do Android): sair fecha o app.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('bbox/device'),
            (c) async => null,
          );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (c) async {
            calls.add(c.method);
            return null;
          });
    });

    Future<void> back(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pump();
    }

    testWidgets('fora do Início, voltar vai para o Início', (tester) async {
      await pumpHome(
        tester,
        MemoryStorage()
          ..playlist = pl()
          ..vod = pl(),
      );
      await tester.tap(liveTab());
      await tester.pumpAndSettle();
      expect(find.byType(LiveScreen), findsOneWidget);
      await back(tester);
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(calls, isNot(contains('SystemNavigator.pop')));
    });

    testWidgets('no Início, só sai apertando voltar duas vezes', (
      tester,
    ) async {
      await pumpHome(
        tester,
        MemoryStorage()
          ..playlist = pl()
          ..vod = pl(),
      );
      await back(tester);
      expect(find.text('Aperte voltar de novo para sair'), findsOneWidget);
      expect(calls, isNot(contains('SystemNavigator.pop')));
      await back(tester);
      await tester.pump();
      expect(calls, contains('SystemNavigator.pop'));
    });

    testWidgets('segundo voltar depois de 2 s não sai', (tester) async {
      await pumpHome(
        tester,
        MemoryStorage()
          ..playlist = pl()
          ..vod = pl(),
      );
      await back(tester);
      await tester.pump(const Duration(seconds: 3));
      await back(tester);
      await tester.pump();
      expect(calls, isNot(contains('SystemNavigator.pop')));
    });
  });
}

/// Tooltip do item focado (ícones).
String? focusedTooltip() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return null;
  String? found;
  void visit(Element e) {
    if (found != null) return;
    final w = e.widget;
    if (w is Tooltip) {
      found = w.message;
      return;
    }
    e.visitChildren(visit);
  }

  (ctx as Element).visitChildren(visit);
  return found;
}

/// Aba "Ao vivo" da barra. O Início também tem uma fileira "Ao vivo"; a barra
/// fica por cima do conteúdo, então é o último texto encontrado.
Finder liveTab() => find.text('Ao vivo').last;

/// A lista de filmes e séries só termina de ler quando o teste manda.
class _SlowVodStorage extends MemoryStorage {
  final release = Completer<void>();
  @override
  Future<SavedPlaylist?> loadPlaylist([
    PlaylistKind kind = PlaylistKind.channels,
  ]) async {
    if (kind == PlaylistKind.vod) await release.future;
    return super.loadPlaylist(kind);
  }
}

/// O foco está na engrenagem dos Ajustes.
bool onGear() => FocusManager.instance.primaryFocus?.debugLabel == 'engrenagem';
