import 'package:bbox/app/brand.dart';
import 'package:bbox/app/theme.dart';
import 'package:bbox/app/ui_scale.dart';
import 'package:bbox/main.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('escala de TV: aparelho TV ou tela muito larga', () {
    expect(UiScale.resolve(width: 1280, tvDevice: true).isTv, isTrue);
    expect(UiScale.resolve(width: 1280, tvDevice: false).isTv, isFalse);
    expect(UiScale.resolve(width: 1920, tvDevice: false).isTv, isTrue);
    expect(
      UiScale.resolve(width: 960, tvDevice: true).isTv,
      isFalse,
      reason: 'TV em janela pequena? usa normal',
    );
    expect(UiScale.resolve(width: 1280, tvDevice: false).factor, 1.0);
    expect(
      UiScale.resolve(width: 1920, tvDevice: false).factor,
      greaterThan(1.2),
    );
    expect(UiScale.resolve(width: 400, tvDevice: false).isPhone, isTrue);
  });

  test('tema com a identidade vermelha', () {
    final t = buildTheme();
    expect(t.colorScheme.primary, const Color(0xFFE50914));
    expect(t.colorScheme.onPrimary, const Color(0xFFFFFFFF));
    expect(t.scaffoldBackgroundColor, const Color(0xFF141414));
    expect(Brand.accent, const Color(0xFFE50914));
  });

  testWidgets('sem escopo vale 1.0; o app fornece a escala', (tester) async {
    late UiScale outside, inside;
    await tester.pumpWidget(
      Builder(
        builder: (c) {
          outside = UiScale.of(c);
          return const SizedBox();
        },
      ),
    );
    expect(outside.factor, 1.0);
    await tester.pumpWidget(
      BboxApp(
        tvDevice: true,
        home: Builder(
          builder: (c) {
            inside = UiScale.of(c);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(inside.isTv, isFalse, reason: 'tela de teste 800 px');
  });

  testWidgets('botão Assistir é vermelho e ganha contorno branco com o mouse', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: FilledButton(
            style: playButtonStyle,
            onPressed: () {},
            child: const Text('Assistir'),
          ),
        ),
      ),
    );
    BorderSide? side() {
      final m = tester.widget<Material>(
        find.descendant(
          of: find.byType(FilledButton),
          matching: find.byType(Material),
        ),
      );
      return (m.shape! as OutlinedBorder).side;
    }

    final bg = tester.widget<Material>(
      find.descendant(
        of: find.byType(FilledButton),
        matching: find.byType(Material),
      ),
    );
    expect(bg.color, Brand.accent);
    expect(side(), BorderSide.none);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(FilledButton)));
    await tester.pumpAndSettle();
    expect(side()!.color, Colors.white);
  });
}
