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

  testWidgets('mostra tempo, busca e troca faixas', (tester) async {
    Duration? sought;
    String? audio, sub;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VodControls(
            position: const Duration(minutes: 5, seconds: 12),
            duration: const Duration(hours: 1, minutes: 32, seconds: 10),
            onSeek: (d) => sought = d,
            audioTracks: const [
              TrackOption('1', 'Português'),
              TrackOption('2', 'Inglês'),
            ],
            subtitleTracks: const [
              TrackOption('no', 'Desligadas'),
              TrackOption('3', 'Português'),
            ],
            onAudio: (id) => audio = id,
            onSubtitle: (id) => sub = id,
          ),
        ),
      ),
    );
    expect(find.text('5:12 / 1:32:10'), findsOneWidget);
    await tester.tap(find.byType(Slider));
    expect(sought, isNotNull);
    await tester.tap(find.text('Áudio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inglês'));
    await tester.pumpAndSettle();
    expect(audio, '2');
    await tester.tap(find.text('Legendas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desligadas'));
    await tester.pumpAndSettle();
    expect(sub, 'no');
  });

  testWidgets('Velocidade escolhe e chama onSpeed', (tester) async {
    double? speed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VodControls(
            position: Duration.zero,
            duration: const Duration(minutes: 10),
            onSeek: (_) {},
            speed: 1,
            onSpeed: (s) => speed = s,
          ),
        ),
      ),
    );
    expect(find.text('Velocidade 1×'), findsOneWidget);
    await tester.tap(find.text('Velocidade 1×'));
    await tester.pumpAndSettle();
    for (final t in ['0,75×', '1×', '1,25×', '1,5×', '2×']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    await tester.tap(find.text('1,5×'));
    await tester.pumpAndSettle();
    expect(speed, 1.5);
  });

  testWidgets('Velocidade abre com o foco na velocidade atual', (tester) async {
    double? speed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VodControls(
            position: Duration.zero,
            duration: const Duration(minutes: 10),
            onSeek: (_) {},
            speed: 1.25,
            onSpeed: (s) => speed = s,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Velocidade 1,25×'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(speed, 1.25);
  });
}
