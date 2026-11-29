import 'package:bbox/features/player/vod_controls.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('formato de tempo', () {
    expect(formatDuration(const Duration(minutes: 5, seconds: 12)), '5:12');
    expect(
      formatDuration(const Duration(hours: 1, minutes: 32, seconds: 10)),
      '1:32:10',
    );
    expect(formatDuration(Duration.zero), '0:00');
  });

  /// Abre o menu e devolve onde a escolha vai parar.
  Future<List<String?>> open(
    WidgetTester tester,
    List<TrackOption> options, {
    String? current,
  }) async {
    final picked = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => TextButton(
            onPressed: () async => picked.add(
              await pickOption(ctx, 'Velocidade', options, current: current),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    return picked;
  }

  final speeds = [for (final v in kSpeeds) TrackOption('$v', speedLabel(v))];

  testWidgets('menu: tocar escolhe a opção', (tester) async {
    final picked = await open(tester, speeds);
    for (final t in ['0,75×', '1×', '1,25×', '1,5×', '2×']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    await tester.tap(find.text('1,5×'));
    await tester.pumpAndSettle();
    expect(picked, ['1.5']);
  });

  testWidgets('menu abre com o foco na opção atual (OK não troca)', (
    tester,
  ) async {
    final picked = await open(tester, speeds, current: '1.25');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(picked, ['1.25']);
  });
}
