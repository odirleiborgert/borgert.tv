import 'package:material_ui/material_ui.dart';

import '../app/brand.dart';

/// Imagem de fundo (destaque, ficha) que entra com fade e escurece para o
/// lado do texto e para baixo, onde começam as fileiras.
class BackdropImage extends StatelessWidget {
  const BackdropImage({
    super.key,
    required this.url,
    required this.fallback,
    this.leftFade = true,
  });

  final String? url;
  final Widget fallback;

  /// Escurece a esquerda (texto em cima). Celular em retrato pode desligar.
  final bool leftFade;

  @override
  Widget build(BuildContext context) {
    final u = url;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (u == null)
          fallback
        else
          Image.network(
            u,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            frameBuilder: (_, child, frame, sync) => AnimatedOpacity(
              opacity: sync || frame != null ? 1 : 0,
              duration: Brand.normal,
              child: child,
            ),
            errorBuilder: (_, _, _) => fallback,
          ),
        if (leftFade)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xF0141414),
                  Color(0x99141414),
                  Brand.backgroundClear,
                ],
                stops: [0, 0.45, 0.8],
              ),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Brand.background, Brand.backgroundClear],
              stops: [0, 0.45],
            ),
          ),
        ),
      ],
    );
  }
}
