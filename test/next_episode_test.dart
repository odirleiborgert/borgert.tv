import 'package:bbox/features/player/next_episode_overlay.dart';
import 'package:bbox/features/player/player_key_scope.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<(List<String>,)> pump(WidgetTester tester) async {
  final calls = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: NextEpisodeOverlay(
          title: 'T1 · E02',
          onPlay: () => calls.add('play'),
          onCancel: () => calls.add('cancel'),
        ),
      ),
    ),
  );
  return (calls,);
}

void main() {
  testWidgets('conta 10 → 0 e toca', (tester) async {
    final (calls,) = await pump(tester);
    expect(find.text('Próximo episódio em 10 s'), findsOneWidget);
    expect(find.text('T1 · E02'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Próximo episódio em 7 s'), findsOneWidget);
    expect(calls, isEmpty);
    await tester.pump(const Duration(seconds: 7));
    expect(calls, ['play']);
    await tester.pump(const Duration(seconds: 5));
    expect(calls, ['play'], reason: 'uma vez só');
  });

  testWidgets('Cancelar não toca', (tester) async {
    final (calls,) = await pump(tester);
    await tester.tap(find.text('Cancelar'));
    await tester.pump(const Duration(seconds: 12));
    expect(calls, ['cancel']);
  });

  testWidgets('Enter em Assistir agora (foco inicial) toca na hora', (
    tester,
  ) async {
    final (calls,) = await pump(tester);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(calls, ['play']);
    await tester.pump(const Duration(seconds: 12));
    expect(calls, ['play']);
  });

  testWidgets(
    'dentro do player (que já tem o foco): Enter toca e Esc cancela',
    (tester) async {
      final calls = <String>[];
      final show = ValueNotifier(false);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PlayerKeyScope(
              onKey: (_) => false,
              child: ValueListenableBuilder<bool>(
                valueListenable: show,
                builder: (_, v, _) => v
                    ? NextEpisodeOverlay(
                        title: 'E2',
                        onPlay: () => calls.add('play'),
                        onCancel: () => calls.add('cancel'),
                      )
                    : const SizedBox(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      show.value = true;
      await tester.pump();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(calls, ['play']);

      show.value = false;
      await tester.pump();
      show.value = true;
      await tester.pump();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(calls, ['play', 'cancel']);
    },
  );
}
