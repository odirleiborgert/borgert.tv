import 'package:bbox/widgets/backdrop_image.dart';
import 'package:bbox/widgets/focusable_tile.dart';
import 'package:bbox/widgets/shimmer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('foco aplica a escala pedida; sem foco 1.0; Enter seleciona', (
    tester,
  ) async {
    var selected = 0;
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: FocusableTile(
              focusNode: node,
              focusScale: 1.08,
              onSelect: () => selected++,
              child: const SizedBox(width: 100, height: 150),
            ),
          ),
        ),
      ),
    );
    double scale() =>
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;
    expect(scale(), 1.0);
    node.requestFocus();
    await tester.pumpAndSettle();
    expect(scale(), 1.08);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(selected, 1);
  });

  testWidgets('fundo sem imagem mostra a reserva', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: BackdropImage(url: null, fallback: Text('reserva')),
      ),
    );
    expect(find.text('reserva'), findsOneWidget);
  });

  testWidgets('brilho desenha e para ao sair', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Shimmer(width: 100, height: 60)),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Shimmer), findsOneWidget);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
  });

  testWidgets('brilho para sozinho depois de alguns segundos (TV Box)', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Shimmer(width: 100, height: 60)),
    );
    await tester.pump(const Duration(seconds: 8));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
