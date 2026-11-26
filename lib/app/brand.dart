import 'package:material_ui/material_ui.dart';

/// Identidade do Bbox. Trocar a marca = editar só este arquivo (e theme.dart).
class Brand {
  static const name = 'Bbox';
  static const logoText = 'bbox';

  // Cores
  static const accent = Color(0xFF00D9A3); // verde-água
  static const accentDark = Color(0xFF0077B6); // azul do degradê
  static const onAccent = Color(0xFF04121C); // texto sobre o verde
  static const background = Color(0xFF0A0D12);
  static const surface = Color(0xFF141922);
  static const surfaceHigh = Color(0xFF1C232E);
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFFA9B4C2);
  static const textDisabled = Color(0xFF5C6675);

  static const accentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accentDark],
  );

  // Formas e tempos
  static const radius = 8.0;
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 220);
}

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) => Text(
    Brand.logoText,
    style: TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w900,
      letterSpacing: -size * 0.05,
      color: Brand.accent,
      height: 1,
    ),
  );
}
