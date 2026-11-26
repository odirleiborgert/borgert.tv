import 'package:material_ui/material_ui.dart';

import '../app/brand.dart';

/// Brilho passando enquanto a imagem carrega.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, this.width, this.height, this.radius});
  final double? width;
  final double? height;
  final BorderRadius? radius;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(count: 4); // ~5 s; depois fica parado (TV Box fraco)

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: widget.radius ?? BorderRadius.circular(Brand.radius),
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final t = _c.value * 3 - 1; // -1 → 2
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(t - 1, -0.3),
              end: Alignment(t, 0.3),
              colors: const [Brand.surface, Brand.surfaceHigh, Brand.surface],
            ),
          ),
        );
      },
    ),
  );
}
