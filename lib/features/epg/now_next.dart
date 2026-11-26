import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/epg_provider.dart';
import '../../core/channel.dart';
import '../../core/epg/epg_guide.dart';
import 'epg_format.dart';

/// Programa atual (com barra de progresso) e o próximo.
/// Sem guia configurado não mostra nada; canal sem dados → "Sem programação".
class NowNext extends ConsumerWidget {
  const NowNext({super.key, required this.channel, this.compact = false});
  final Channel channel;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final guide = ref.watch(epgProvider).value;
    if (guide == null) return const SizedBox.shrink();
    final now = ref.watch(clockProvider)();
    final current = guide.nowFor(channel.url, now);
    final next = guide.nextFor(channel.url, now);
    const dim = TextStyle(color: Brand.textSecondary, fontSize: 12);

    if (current == null && next == null) {
      return const Text('Sem programação', style: dim);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (current != null)
          Row(
            children: [
              Flexible(
                child: Text(
                  current.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: compact ? 13 : 15),
                ),
              ),
              const SizedBox(width: 8),
              Text('${hhmm(current.start)}–${hhmm(current.stop)}', style: dim),
            ],
          ),
        if (current != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: SizedBox(
              width: compact ? 160 : 260,
              child: LinearProgressIndicator(
                value: progressOf(current, now),
                minHeight: 3,
                color: Brand.accent,
                backgroundColor: Colors.white12,
              ),
            ),
          ),
        if (next != null)
          Text(
            'a seguir: ${next.title} ${hhmm(next.start)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: dim,
          ),
      ],
    );
  }
}
