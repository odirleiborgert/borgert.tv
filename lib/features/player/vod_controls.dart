import 'package:material_ui/material_ui.dart';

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

/// Velocidades oferecidas.
const kSpeeds = [0.75, 1.0, 1.25, 1.5, 2.0];

/// "1,25×", "2×".
String speedLabel(double v) {
  final t = v == v.roundToDouble()
      ? v.toStringAsFixed(0)
      : v.toString().replaceAll('.', ',');
  return '$t×';
}

/// Menu de opções (Áudio, Legendas, Versão…) com o foco na atual: OK sem
/// mexer não troca nada. Devolve o id escolhido ou null se cancelou.
Future<String?> pickOption(
  BuildContext context,
  String title,
  List<TrackOption> options, {
  String? current,
}) {
  final at = options.indexWhere((o) => o.id == current);
  final focusIndex = at < 0 ? 0 : at;
  return showDialog<String>(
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
}
