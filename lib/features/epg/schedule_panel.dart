import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/epg_provider.dart';
import '../../core/channel.dart';
import '../../widgets/focusable_tile.dart';
import 'epg_format.dart';

/// Programação do dia de um canal. Esc ou G fecham.
class SchedulePanel extends ConsumerStatefulWidget {
  const SchedulePanel({
    super.key,
    required this.channel,
    required this.onClose,
  });
  final Channel channel;
  final VoidCallback onClose;

  @override
  ConsumerState<SchedulePanel> createState() => _SchedulePanelState();
}

class _SchedulePanelState extends ConsumerState<SchedulePanel> {
  final _currentNode = FocusNode(debugLabel: 'programa-atual');
  final _panelNode = FocusNode(debugLabel: 'programacao');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_currentNode.context != null) {
        _currentNode.requestFocus();
      } else {
        _panelNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _currentNode.dispose();
    _panelNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final guide = ref.watch(epgProvider).value;
    final now = ref.watch(clockProvider)();
    final day = guide?.dayFor(widget.channel.url, now) ?? const [];
    final current = guide?.nowFor(widget.channel.url, now);

    return Focus(
      focusNode: _panelNode,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.escape ||
                event.logicalKey == LogicalKeyboardKey.keyG ||
                event.logicalKey == LogicalKeyboardKey.goBack)) {
          widget.onClose();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Container(
        width: 520,
        constraints: const BoxConstraints(maxHeight: 560),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Brand.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Programação · ${widget.channel.name}',
              style: Theme.of(context).textTheme.titleMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            if (day.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Este canal não tem programação publicada.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              Flexible(
                child: FocusTraversalGroup(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final p in day)
                        FocusableTile(
                          focusNode: identical(p, current)
                              ? _currentNode
                              : null,
                          selected: identical(p, current),
                          onSelect: widget.onClose,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 56,
                                  child: Text(
                                    hhmm(p.start),
                                    style: const TextStyle(
                                      color: Brand.textSecondary,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (identical(p, current) &&
                                          p.description != null)
                                        Text(
                                          p.description!,
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Brand.textSecondary,
                                            fontSize: 12,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (identical(p, current))
                                  Container(
                                    margin: const EdgeInsets.only(left: 8),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Brand.accent,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'AO VIVO',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            const Text(
              'Esc ou G fecha',
              style: TextStyle(color: Brand.textDisabled, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// Abre a programação do canal num diálogo.
Future<void> showSchedule(BuildContext context, Channel channel) =>
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: SchedulePanel(
          channel: channel,
          onClose: () => Navigator.pop(ctx),
        ),
      ),
    );
