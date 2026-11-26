import 'package:material_ui/material_ui.dart';

import 'brand.dart';

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: Brand.accent,
    surface: Brand.surface,
  );
  return ThemeData(
    colorScheme: scheme,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: Brand.background,
    focusColor: Brand.accent.withValues(alpha: 0.35),
    useMaterial3: true,
  );
}
