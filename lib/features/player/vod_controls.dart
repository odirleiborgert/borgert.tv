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

/// Atrasos de legenda oferecidos (s).
const kSubDelays = [
  -3.0,
  -2.5,
  -2.0,
  -1.5,
  -1.0,
  -0.5,
  0.0,
  0.5,
  1.0,
  1.5,
  2.0,
  2.5,
  3.0,
];

/// "+0,5 s", "−1 s", "0 s".
String delayLabel(double v) {
  if (v == 0) return '0 s';
  final abs = v.abs();
  final t = abs == abs.roundToDouble()
      ? abs.toStringAsFixed(0)
      : abs.toString().replaceAll('.', ',');
  return '${v > 0 ? '+' : '−'}$t s';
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
    this.currentSubtitle,
    this.versions = const [],
    this.currentVersion,
    this.onVersion,
    this.subDelay = 0,
    this.onSubDelay,
  });

  /// Legenda em uso (marcada na lista).
  final String? currentSubtitle;

  /// Versões (Dublado, Legendado…); o botão aparece com mais de uma.
  final List<TrackOption> versions;
  final String? currentVersion;
  final ValueChanged<String>? onVersion;

  /// Atraso da legenda em segundos (sem [onSubDelay], o botão não aparece).
  final double subDelay;
  final ValueChanged<double>? onSubDelay;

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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  '${formatDuration(position)} / ${formatDuration(duration)}',
                ),
              ),
              const SizedBox(width: 12),
              // Muitos botões numa tela estreita: quebram de linha.
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.end,
                  children: [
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
                          [
                            for (final v in kSpeeds)
                              TrackOption('$v', speedLabel(v)),
                          ],
                          (id) => onSpeed!(double.parse(id)),
                          current: '$speed',
                        ),
                        icon: const Icon(Icons.speed),
                        label: Text('Velocidade ${speedLabel(speed)}'),
                      ),
                    if (versions.length > 1)
                      TextButton.icon(
                        onPressed: () => _pick(
                          context,
                          'Versão',
                          versions,
                          onVersion,
                          current: currentVersion,
                        ),
                        icon: const Icon(Icons.swap_horiz),
                        label: const Text('Versão'),
                      ),
                    if (subtitleTracks.length > 1)
                      TextButton.icon(
                        onPressed: () => _pick(
                          context,
                          'Legendas',
                          subtitleTracks,
                          onSubtitle,
                          current: currentSubtitle,
                        ),
                        icon: const Icon(Icons.subtitles),
                        label: const Text('Legendas'),
                      ),
                    if (onSubDelay != null)
                      TextButton.icon(
                        onPressed: () => _pick(
                          context,
                          'Sincronia da legenda',
                          [
                            for (final v in kSubDelays)
                              TrackOption('$v', delayLabel(v)),
                          ],
                          (id) => onSubDelay!(double.parse(id)),
                          current: '$subDelay',
                        ),
                        icon: const Icon(Icons.av_timer),
                        label: Text(
                          subDelay == 0
                              ? 'Sincronia'
                              : 'Sincronia ${delayLabel(subDelay)}',
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
