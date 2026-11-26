import 'package:bbox/features/player/player_key_scope.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('teclas continuam chegando quando o botão focado some', (
    tester,
  ) async {
    final keys = <LogicalKeyboardKey>[];
    final show = ValueNotifier(true);
    final button = FocusNode();
    addTearDown(button.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerKeyScope(
            onKey: (k) {
              keys.add(k);
              return true;
            },
            child: ValueListenableBuilder<bool>(
              valueListenable: show,
              builder: (_, v, _) => v
                  ? TextButton(
                      focusNode: button,
                      onPressed: () {},
                      child: const Text('Áudio'),
                    )
                  : const SizedBox(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    button.requestFocus(); // ↓ do controle leva o foco ao botão
    await tester.pump();
    expect(button.hasPrimaryFocus, isTrue);
    show.value = false; // controles somem
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(keys, contains(LogicalKeyboardKey.arrowRight));
  });
}
