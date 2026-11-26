import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../core/channel.dart';

/// Logo do canal; sem logo ou com falha, mostra a inicial do nome.
class ChannelLogo extends StatelessWidget {
  const ChannelLogo({super.key, required this.channel, this.size = 40});
  final Channel channel;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Brand.accent.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        channel.name.isEmpty
            ? '?'
            : channel.name.characters.first.toUpperCase(),
        style: TextStyle(fontSize: size * 0.45, fontWeight: FontWeight.w700),
      ),
    );
    final logo = channel.logo;
    if (logo == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        logo,
        width: size,
        height: size,
        fit: BoxFit.contain,
        cacheWidth: (size * 2).round(),
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}
