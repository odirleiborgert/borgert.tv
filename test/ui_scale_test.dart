import 'package:bbox/app/brand.dart';
import 'package:bbox/app/theme.dart';
import 'package:bbox/app/ui_scale.dart';
import 'package:bbox/main.dart';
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

  test('tema com a identidade verde-água', () {
    final t = buildTheme();
    expect(t.colorScheme.primary, const Color(0xFF00D9A3));
    expect(t.colorScheme.onPrimary, const Color(0xFF04121C));
    expect(t.scaffoldBackgroundColor, const Color(0xFF0A0D12));
    expect(Brand.accent, const Color(0xFF00D9A3));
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
}
