import 'package:material_ui/material_ui.dart';

/// Identidade do Bbox. Trocar a marca = editar só este arquivo (e theme.dart).
class Brand {
  static const name = 'Bbox';
  static const logoText = 'bbox';
  static const accent = Color(0xFF2F6BFF);
  static const background = Color(0xFF0B0F1A);
  static const surface = Color(0xFF151B2B);
}

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) => Text(
        Brand.logoText,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: Brand.accent,
        ),
      );
}
