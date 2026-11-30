import 'package:bbox/app/open_players.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('libera cada player uma vez só', () async {
    final r = OpenPlayers();
    var closed = 0;
    final a = Object();
    r.add(a, () async => closed++);
    await r.release(a);
    await r.release(a);
    expect(closed, 1);
  });

  test('releaseAll libera todos e esvazia', () async {
    final r = OpenPlayers();
    final closed = <String>[];
    r.add('a', () async => closed.add('a'));
    r.add('b', () async => closed.add('b'));
    await r.releaseAll();
    expect(closed..sort(), ['a', 'b']);
    expect(r.isEmpty, isTrue);
    await r.release('a');
    expect(closed.length, 2, reason: 'já liberado não libera de novo');
  });

  test('falha ao liberar um não impede os outros', () async {
    final r = OpenPlayers();
    var ok = false;
    r.add('ruim', () async => throw StateError('x'));
    r.add('bom', () async => ok = true);
    await r.releaseAll();
    expect(ok, isTrue);
  });

  group('voltar na tela inicial', () {
    late List<MethodCall> calls;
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
            calls.add(c);
            return null;
          });
    });

    Future<(OpenPlayers, List<String>)> pumpApp(WidgetTester tester) async {
      final players = OpenPlayers();
      final closed = <String>[];
      players.add('preview', () async => closed.add('preview'));
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ExitGuard(
          players: players,
          navigatorKey: nav,
          child: MaterialApp(navigatorKey: nav, home: const Text('início')),
        ),
      );
      return (players, closed);
    }

    testWidgets('libera os players antes de fechar o app', (tester) async {
      final (_, closed) = await pumpApp(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(closed, ['preview']);
      expect(calls.map((c) => c.method), contains('SystemNavigator.pop'));
    });

    testWidgets(
      'no Android só manda o app para o fundo (lista fica na memória)',
      (tester) async {
        final device = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(const MethodChannel('bbox/device'), (
              c,
            ) async {
              device.add(c.method);
              return true;
            });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(
                const MethodChannel('bbox/device'),
                null,
              ),
        );
        final (_, closed) = await pumpApp(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(closed, ['preview']);
        expect(device, ['moveToBack']);
        expect(
          calls.map((c) => c.method),
          isNot(contains('SystemNavigator.pop')),
        );
      },
    );

    testWidgets('com tela por cima, voltar só fecha a tela', (tester) async {
      final (players, closed) = await pumpApp(tester);
      final ctx = tester.element(find.text('início'));
      Navigator.of(ctx)
          .push(MaterialPageRoute<void>(builder: (_) => const Text('detalhe')));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('início'), findsOneWidget);
      expect(closed, isEmpty);
      expect(players.isEmpty, isFalse);
      expect(
        calls.map((c) => c.method),
        isNot(contains('SystemNavigator.pop')),
      );
    });
  });

  group('um toque no voltar volta uma vez só', () {
    Future<void> pump(WidgetTester tester, {required bool screenHandles}) {
      final nav = GlobalKey<NavigatorState>();
      return tester.pumpWidget(
        ExitGuard(
          navigatorKey: nav,
          child: MaterialApp(
            navigatorKey: nav,
            home: Focus(
              autofocus: true,
              onKeyEvent: (_, e) =>
                  screenHandles &&
                      e is KeyDownEvent &&
                      e.logicalKey == LogicalKeyboardKey.escape
                  ? KeyEventResult.handled
                  : KeyEventResult.ignored,
              child: const Text('tela'),
            ),
          ),
        ),
      );
    }

    testWidgets('tela tratou a tecla: a solta não vira voltar do sistema', (
      tester,
    ) async {
      await pump(tester, screenHandles: true);
      await tester.pump();
      expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.escape), isTrue);
      expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.escape), isTrue);
    });

    testWidgets('ninguém tratou: segue para o Android (voltar normal)', (
      tester,
    ) async {
      await pump(tester, screenHandles: false);
      await tester.pump();
      expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.escape), isFalse);
      expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.escape), isFalse);
    });
  });
}
