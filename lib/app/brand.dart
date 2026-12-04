import 'package:material_ui/material_ui.dart';

/// Identidade do Borgertflix. Trocar a marca = editar só este arquivo (e theme.dart).
class Brand {
  static const name = 'Borgertflix';

  /// Nome escrito no logotipo.
  static const wordmark = 'BORGERTFLIX';

  // Cores
  static const accent = Color(0xFFE50914); // vermelho
  static const accentDark = Color(0xFFB20710); // vermelho escuro do degradê
  static const onAccent = Color(0xFFFFFFFF); // texto sobre o vermelho
  static const background = Color(0xFF141414); // preto-grafite
  static const surface = Color(0xFF1F1F1F);
  static const surfaceHigh = Color(0xFF2B2B2B);
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFFB3B3B3);
  static const textDisabled = Color(0xFF6D6D6D);

  /// Fundo transparente (degradês que somem sobre o fundo).
  static const backgroundClear = Color(0x00141414);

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

/// Logotipo: "BORGERTFLIX" em vermelho, letras altas e estreitas com as das
/// pontas maiores (o nome parece curvado), seguido da telinha com ".TV".
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 28});

  /// Altura das letras do nome (no meio; as das pontas crescem um pouco).
  final double size;

  @override
  Widget build(BuildContext context) {
    final stroke = (size * 0.09).clamp(1.5, 6.0);
    final screenH = size * 0.95;
    const letters = Brand.wordmark;
    final mid = (letters.length - 1) / 2;
    // Bebas Neue: a maiúscula ocupa 0,7 do tamanho da fonte.
    final font = TextStyle(
      fontFamily: 'BebasNeue',
      fontSize: size / 0.7,
      height: 1,
      letterSpacing: size * 0.03,
      color: Brand.accent,
    );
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
            for (var i = 0; i < letters.length; i++)
              Transform.scale(
                scaleX: 1,
                scaleY: 1 + 0.16 * ((i - mid) / mid) * ((i - mid) / mid),
                // Contorno da mesma cor engrossa a letra (traço do Netflix).
                child: Stack(
                  children: [
                    Text(
                      letters[i],
                      style: font.copyWith(
                        color: null,
                        foreground: Paint()
                          ..color = Brand.accent
                          ..style = PaintingStyle.stroke
                          ..strokeWidth = size * 0.03
                          ..strokeJoin = StrokeJoin.miter,
                      ),
                    ),
                    Text(letters[i], style: font),
                  ],
                ),
              ),
            SizedBox(width: size * 0.22),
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
                    style: font.copyWith(fontSize: size * 0.52 / 0.7),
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
