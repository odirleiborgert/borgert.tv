import 'package:bbox/app/fullscreen.dart';
import 'package:bbox/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late List<bool> calls;
  setUp(() {
    calls = [];
    WindowFullscreen.reset(native: (on) async => calls.add(on));
  });

  testWidgets('F11 liga e desliga a tela cheia do app', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: BboxApp(
          home: Scaffold(body: Focus(autofocus: true, child: Text('x'))),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.pump();
    expect(WindowFullscreen.app, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.pump();
    expect(WindowFullscreen.app, isFalse);
    expect(calls, [true, false]);
  });

  test('sair da tela cheia do player não tira o app da tela cheia', () async {
    await WindowFullscreen.toggleApp(); // F11
    await WindowFullscreen.player(true); // F no player
    await WindowFullscreen.player(false); // sai do player
    expect(calls, [true, true, true]);
    await WindowFullscreen.toggleApp(); // F11 de novo
    expect(calls.last, isFalse);
  });

  test('sem F11, o player entra e sai normalmente', () async {
    await WindowFullscreen.player(true);
    await WindowFullscreen.player(false);
    expect(calls, [true, false]);
  });
}
