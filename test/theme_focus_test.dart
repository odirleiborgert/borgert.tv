import 'package:bbox/app/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('botões com foco ganham contorno branco; sem foco, nenhum', () {
    final t = buildTheme();
    final styles = {
      'FilledButton': t.filledButtonTheme.style!,
      'OutlinedButton': t.outlinedButtonTheme.style!,
      'TextButton': t.textButtonTheme.style!,
    };
    for (final MapEntry(key: name, value: style) in styles.entries) {
      final focused = style.side!.resolve({WidgetState.focused})!;
      expect(focused.color, Colors.white, reason: name);
      expect(focused.width, greaterThanOrEqualTo(2), reason: name);
      expect(style.side!.resolve({}), BorderSide.none, reason: name);
    }
  });
}
