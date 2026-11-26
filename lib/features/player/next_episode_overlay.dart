import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';

/// "Próximo episódio em 10 s" com Cancelar e Assistir agora.
class NextEpisodeOverlay extends StatefulWidget {
  const NextEpisodeOverlay({
    super.key,
    required this.title,
    required this.onPlay,
    required this.onCancel,
    this.seconds = 10,
  });

  final String title;
  final VoidCallback onPlay;
  final VoidCallback onCancel;
  final int seconds;

  @override
  State<NextEpisodeOverlay> createState() => _NextEpisodeOverlayState();
}

class _NextEpisodeOverlayState extends State<NextEpisodeOverlay> {
  late int _left = widget.seconds;
  Timer? _timer;
  bool _done = false;
  final _playFocus = FocusNode(debugLabel: 'proximo');

  @override
  void initState() {
    super.initState();
    // O player já tem o foco (autofocus não pega): pede explicitamente.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _playFocus.requestFocus();
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_left <= 1) {
        _finish(widget.onPlay);
      } else {
        setState(() => _left--);
      }
    });
  }

  void _finish(VoidCallback action) {
    if (_done) return;
    _done = true;
    _timer?.cancel();
    action();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _playFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    // Voltar/Esc cancela a contagem.
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          _finish(widget.onCancel),
      const SingleActivator(LogicalKeyboardKey.goBack): () =>
          _finish(widget.onCancel),
      const SingleActivator(LogicalKeyboardKey.browserBack): () =>
          _finish(widget.onCancel),
    },
    child: Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Brand.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Próximo episódio em $_left s',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            widget.title,
            style: const TextStyle(color: Brand.textSecondary),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                focusNode: _playFocus,
                onPressed: () => _finish(widget.onPlay),
                icon: const Icon(Icons.skip_next),
                label: const Text('Assistir agora'),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: () => _finish(widget.onCancel),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
