import 'package:material_ui/material_ui.dart';

import 'brand.dart';

ThemeData buildTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: Brand.accent,
        brightness: Brightness.dark,
      ).copyWith(
        primary: Brand.accent,
        onPrimary: Brand.onAccent,
        secondary: Brand.accentDark,
        surface: Brand.surface,
        onSurface: Brand.textPrimary,
        onSurfaceVariant: Brand.textSecondary,
        surfaceContainerHigh: Brand.surfaceHigh,
      );
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Brand.radius),
  );
  return ThemeData(
    colorScheme: scheme,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: Brand.background,
    canvasColor: Brand.background,
    focusColor: Brand.accent.withValues(alpha: 0.30),
    useMaterial3: true,
    textTheme: const TextTheme(
      headlineLarge: TextStyle(fontWeight: FontWeight.w900, letterSpacing: -1),
      headlineMedium: TextStyle(
        fontWeight: FontWeight.w900,
        letterSpacing: -0.8,
      ),
      titleLarge: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.3),
      titleMedium: TextStyle(fontWeight: FontWeight.w700),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.accent,
        foregroundColor: Brand.onAccent,
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ).copyWith(side: _focusRing),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Brand.textPrimary,
        backgroundColor: Colors.white.withValues(alpha: 0.12),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ).copyWith(side: _focusRing),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Brand.textPrimary,
        shape: shape,
      ).copyWith(side: _focusRing),
    ),
    cardTheme: CardThemeData(
      color: Brand.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Brand.surfaceHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Brand.surfaceHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Brand.radius),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Brand.radius),
        borderSide: const BorderSide(color: Brand.accent, width: 2),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Brand.accent,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeUpPageTransitionsBuilder(),
        TargetPlatform.windows: FadeUpPageTransitionsBuilder(),
        TargetPlatform.linux: FadeUpPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeUpPageTransitionsBuilder(),
        TargetPlatform.iOS: FadeUpPageTransitionsBuilder(),
      },
    ),
  );
}

/// Entrada de tela: esmaece e sobe um pouco.
class FadeUpPageTransitionsBuilder extends PageTransitionsBuilder {
  const FadeUpPageTransitionsBuilder();

  @override
  Duration get transitionDuration => Brand.normal;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.03),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// Botão principal "Assistir": branco com texto preto; com foco ganha um
/// contorno vermelho (o branco do foco sumiria sobre o botão branco). Com o
/// mouse (Windows) o contorno aparece ao passar por cima, como o foco da TV.
final playButtonStyle =
    FilledButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: Colors.black,
      textStyle: const TextStyle(fontWeight: FontWeight.w800),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Brand.radius),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    ).copyWith(
      backgroundColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.focused) || s.contains(WidgetState.hovered)
            ? const Color(0xFFE6E6E6)
            : Colors.white,
      ),
      side: WidgetStateProperty.resolveWith<BorderSide?>(
        (s) =>
            s.contains(WidgetState.focused) || s.contains(WidgetState.hovered)
            ? const BorderSide(color: Brand.accent, width: 3)
            : BorderSide.none,
      ),
    );

/// Botão com foco (controle remoto): contorno branco bem visível — o tom
/// vermelho do foco some sobre o botão vermelho.
final _focusRing = WidgetStateProperty.resolveWith<BorderSide?>(
  (states) => states.contains(WidgetState.focused)
      ? const BorderSide(color: Colors.white, width: 3)
      : BorderSide.none,
);
