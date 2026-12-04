import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import 'live_sync.dart';

/// Quadro de informações técnicas do canal (tecla Info / I no player).
class LiveStatsPanel extends StatelessWidget {
  const LiveStatsPanel({super.key, required this.stats});
  final LiveStats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final rows = <(String, String)>[
      (
        'Vídeo',
        s.width > 0
            ? '${s.codec} ${s.width}×${s.height} · ${s.fps.toStringAsFixed(0)} fps'
            : s.codec,
      ),
      ('Decodificação', s.decoder),
      if (s.bitrateKbps > 0)
        ('Taxa', '${(s.bitrateKbps / 1000).toStringAsFixed(1)} Mbps'),
      ('Atraso', '${s.buffered.toStringAsFixed(1)} s'),
      ('Quadros perdidos', '${s.drops + s.decoderDrops}'),
      ('Travadas', '${s.stalls}'),
      ('Pulos ao vivo', '${s.jumps}'),
      if (s.speed != 1.0) ('Velocidade', '${s.speed.toStringAsFixed(2)}×'),
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Brand.background.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$label  ',
                      style: const TextStyle(color: Brand.textSecondary),
                    ),
                    TextSpan(text: value),
                  ],
                ),
                style: const TextStyle(fontSize: 15),
              ),
            ),
        ],
      ),
    );
  }
}
