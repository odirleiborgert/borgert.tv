import 'package:material_ui/material_ui.dart';

/// Identidade do Borgert.TV. Trocar a marca = editar só este arquivo (e theme.dart).
class Brand {
  static const name = 'Borgert.TV';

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

/// Logotipo: "Borgert" seguido de uma telinha com ".TV" dentro.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 28});

  /// Altura das letras do nome.
  final double size;

  @override
  Widget build(BuildContext context) {
    final stroke = (size * 0.09).clamp(1.5, 6.0);
    final screenH = size * 0.95;
    // Encolhe quando não cabe (celular estreito); nunca aumenta.
    return Semantics(
      label: Brand.name,
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              'Borgert',
              style: TextStyle(
                fontSize: size,
                fontWeight: FontWeight.w900,
                letterSpacing: -size * 0.04,
                color: Brand.textPrimary,
                height: 1,
              ),
            ),
            SizedBox(width: size * 0.18),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(height: size * 0.12),
                Container(
                  height: screenH,
                  padding: EdgeInsets.symmetric(horizontal: size * 0.2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border.all(color: Brand.accent, width: stroke),
                    borderRadius: BorderRadius.circular(screenH * 0.24),
                  ),
                  child: Text(
                    '.TV',
                    style: TextStyle(
                      fontSize: size * 0.5,
                      fontWeight: FontWeight.w900,
                      color: Brand.textPrimary,
                      height: 1,
                    ),
                  ),
                ),
                SizedBox(height: size * 0.08),
                Container(
                  width: size * 0.6,
                  height: stroke,
                  decoration: BoxDecoration(
                    color: Brand.accent,
                    borderRadius: BorderRadius.circular(stroke),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
