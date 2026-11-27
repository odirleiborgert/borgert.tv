import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../widgets/focusable_tile.dart';

/// Uma faixa de áudio ou legenda para escolher.
class TrackOption {
  const TrackOption(this.id, this.label);
  final String id;
  final String label;
}

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}

/// Barra de tempo + botões de áudio e legendas do player de filmes.
const kSpeeds = [0.75, 1.0, 1.25, 1.5, 2.0];

/// "1,25×", "2×".
String speedLabel(double v) {
  final t = v == v.roundToDouble()
      ? v.toStringAsFixed(0)
      : v.toString().replaceAll('.', ',');
  return '$t×';
}

class VodControls extends StatelessWidget {
  const VodControls({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
    this.audioTracks = const [],
    this.subtitleTracks = const [],
    this.onAudio,
    this.onSubtitle,
    this.speed = 1,
    this.onSpeed,
  });

  /// Velocidade atual e troca (sem [onSpeed], o botão não aparece).
  final double speed;
  final ValueChanged<double>? onSpeed;

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;
  final List<TrackOption> audioTracks;
  final List<TrackOption> subtitleTracks;
  final ValueChanged<String>? onAudio;
  final ValueChanged<String>? onSubtitle;

  Future<void> _pick(
    BuildContext context,
    String title,
    List<TrackOption> options,
    ValueChanged<String>? onPick, {
    String? current,
  }) async {
    // Foco na opção atual: OK sem mexer não troca nada.
    final at = options.indexWhere((o) => o.id == current);
    final focusIndex = at < 0 ? 0 : at;
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          for (var i = 0; i < options.length; i++)
            SimpleDialogOption(
              child: FocusableTile(
                autofocus: i == focusIndex,
                selected: i == at,
                onSelect: () => Navigator.pop(ctx, options[i].id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Text(options[i].label),
                ),
              ),
            ),
        ],
      ),
    );
    if (id != null) onPick?.call(id);
  }

  @override
  Widget build(BuildContext context) {
    final total = duration.inMilliseconds;
    final pos = position.inMilliseconds.clamp(0, total > 0 ? total : 0);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      decoration: BoxDecoration(
        color: Brand.background.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeFocus(
            child: Slider(
              value: total > 0 ? pos / total : 0,
              onChanged: total > 0
                  ? (v) => onSeek(Duration(milliseconds: (v * total).round()))
                  : null,
              activeColor: Brand.accent,
            ),
          ),
          Row(
            children: [
              Text('${formatDuration(position)} / ${formatDuration(duration)}'),
              const Spacer(),
              if (audioTracks.length > 1)
                TextButton.icon(
                  onPressed: () =>
                      _pick(context, 'Áudio', audioTracks, onAudio),
                  icon: const Icon(Icons.audiotrack),
                  label: const Text('Áudio'),
                ),
              if (onSpeed != null)
                TextButton.icon(
                  onPressed: () => _pick(
                    context,
                    'Velocidade',
                    [for (final v in kSpeeds) TrackOption('$v', speedLabel(v))],
                    (id) => onSpeed!(double.parse(id)),
                    current: '$speed',
                  ),
                  icon: const Icon(Icons.speed),
                  label: Text('Velocidade ${speedLabel(speed)}'),
                ),
              if (subtitleTracks.length > 1)
                TextButton.icon(
                  onPressed: () =>
                      _pick(context, 'Legendas', subtitleTracks, onSubtitle),
                  icon: const Icon(Icons.subtitles),
                  label: const Text('Legendas'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
