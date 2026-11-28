import 'package:flutter/painting.dart';
import 'package:media_kit/media_kit.dart';

/// Atraso do ao vivo em relação à transmissão.
enum LiveLatency { off, balanced, aggressive }

enum SubSize { small, medium, large, xlarge }

enum SubColor { white, yellow }

enum SubBackground { none, outline, box }

/// Abertura, resumo e prévia: botão para pular, pular sozinho ou nada.
enum SkipMode { ask, auto, off }

/// Ajustes de reprodução da casa (valem na próxima abertura do player).
class PlaybackPrefs {
  const PlaybackPrefs({
    this.latency = LiveLatency.off,
    this.fill = false,
    this.subSize = SubSize.medium,
    this.subColor = SubColor.white,
    this.subBackground = SubBackground.outline,
    this.normalizeAudio = false,
    this.skip = SkipMode.ask,
  });

  final SkipMode skip;

  final LiveLatency latency;

  /// Preencher a tela (corta bordas) em vez de faixas pretas.
  final bool fill;
  final SubSize subSize;
  final SubColor subColor;
  final SubBackground subBackground;

  /// Volume equilibrado entre canais, comerciais e cenas.
  final bool normalizeAudio;

  static const defaults = PlaybackPrefs();

  PlaybackPrefs copyWith({
    LiveLatency? latency,
    bool? fill,
    SubSize? subSize,
    SubColor? subColor,
    SubBackground? subBackground,
    bool? normalizeAudio,
    SkipMode? skip,
  }) => PlaybackPrefs(
    latency: latency ?? this.latency,
    fill: fill ?? this.fill,
    subSize: subSize ?? this.subSize,
    subColor: subColor ?? this.subColor,
    subBackground: subBackground ?? this.subBackground,
    normalizeAudio: normalizeAudio ?? this.normalizeAudio,
    skip: skip ?? this.skip,
  );

  Map<String, dynamic> toJson() => {
    'latency': latency.name,
    'fill': fill,
    'subSize': subSize.name,
    'subColor': subColor.name,
    'subBackground': subBackground.name,
    'normalizeAudio': normalizeAudio,
    'skip': skip.name,
  };

  factory PlaybackPrefs.fromJson(Map<String, dynamic> j) {
    T pick<T extends Enum>(List<T> values, Object? v, T fallback) {
      for (final e in values) {
        if (e.name == v) return e;
      }
      return fallback;
    }

    return PlaybackPrefs(
      latency: pick(LiveLatency.values, j['latency'], LiveLatency.off),
      fill: j['fill'] == true,
      subSize: pick(SubSize.values, j['subSize'], SubSize.medium),
      subColor: pick(SubColor.values, j['subColor'], SubColor.white),
      subBackground: pick(
        SubBackground.values,
        j['subBackground'],
        SubBackground.outline,
      ),
      normalizeAudio: j['normalizeAudio'] == true,
      skip: pick(SkipMode.values, j['skip'], SkipMode.ask),
    );
  }
}

/// Opções do mpv para os ajustes ([live]: player de canais/prévia).
Map<String, String> mpvOptions(PlaybackPrefs p, {required bool live}) => {
  if (live && p.latency == LiveLatency.balanced) ...{
    'cache-secs': '4',
    'demuxer-readahead-secs': '4',
  },
  if (live && p.latency == LiveLatency.aggressive) ...{
    'cache-secs': '1',
    'demuxer-readahead-secs': '1',
  },
  if (p.normalizeAudio) 'af': 'lavfi=[dynaudnorm=f=250:g=9]',
};

/// Comandos do mpv antes das opções. O perfil low-latency do próprio mpv
/// só se aplica como comando (como propriedade é ignorado) e acrescenta o
/// nobuffer sem apagar o demuxer-lavf-o que o media_kit configura.
List<List<String>> mpvCommands(PlaybackPrefs p, {required bool live}) => [
  if (live && p.latency == LiveLatency.aggressive)
    ['apply-profile', 'low-latency'],
];

const _black = Color(0xFF000000);

/// Aparência das legendas desenhadas pelo media_kit_video.
TextStyle subtitleStyle(PlaybackPrefs p) => TextStyle(
  fontSize: switch (p.subSize) {
    SubSize.small => 24,
    SubSize.medium => 32,
    SubSize.large => 42,
    SubSize.xlarge => 54,
  },
  height: 1.3,
  fontWeight: FontWeight.w600,
  color: p.subColor == SubColor.yellow
      ? const Color(0xFFFFE14D)
      : const Color(0xFFFFFFFF),
  shadows: p.subBackground == SubBackground.outline
      ? const [
          Shadow(offset: Offset(-1.5, -1.5), color: _black),
          Shadow(offset: Offset(1.5, -1.5), color: _black),
          Shadow(offset: Offset(1.5, 1.5), color: _black),
          Shadow(offset: Offset(-1.5, 1.5), color: _black),
        ]
      : const [],
  backgroundColor: p.subBackground == SubBackground.box
      ? const Color(0x99000000)
      : null,
);

BoxFit videoFit(PlaybackPrefs p) => p.fill ? BoxFit.cover : BoxFit.contain;

/// Aplica os ajustes antes de abrir. O media_kit não avisa quando o mpv
/// recusa algo: opção inválida simplesmente não tem efeito. Erros (player já
/// fechado) são ignorados.
Future<void> applyPlayback(
  Player player,
  PlaybackPrefs p, {
  required bool live,
}) async {
  final native = player.platform;
  if (native is! NativePlayer) return;
  try {
    for (final c in mpvCommands(p, live: live)) {
      await native.command(c);
    }
    for (final MapEntry(:key, :value) in mpvOptions(p, live: live).entries) {
      await native.setProperty(key, value);
    }
  } catch (_) {
    // Player fechado enquanto aplicava: nada a fazer.
  }
}

/// Atraso da legenda em segundos (positivo = legenda depois).
Future<void> setSubtitleDelay(Player player, double seconds) async {
  final native = player.platform;
  if (native is! NativePlayer) return;
  try {
    await native.setProperty('sub-delay', seconds.toStringAsFixed(1));
  } catch (_) {
    // Player fechado.
  }
}
