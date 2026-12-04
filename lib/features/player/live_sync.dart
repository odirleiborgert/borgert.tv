import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

/// O que fazer para voltar ao ponto ao vivo.
@immutable
class SyncStep {
  const SyncStep({this.speed = 1.0, this.seekBy = 0});

  /// Velocidade de reprodução (1.0 = normal).
  final double speed;

  /// Segundos para pular à frente (0 = não pula).
  final double seekBy;

  @override
  bool operator ==(Object other) =>
      other is SyncStep && other.speed == speed && other.seekBy == seekBy;

  @override
  int get hashCode => Object.hash(speed, seekBy);

  @override
  String toString() => 'SyncStep(speed: $speed, seekBy: $seekBy)';
}

/// Leituras (uma por segundo) usadas para medir o atraso.
const syncWindow = 10;

/// Acelerando um pouco o canal alcança o ao vivo sem se notar.
const catchUpSpeed = 1.05;

/// Atraso a mais a partir do qual acelera.
const _speedUpAbove = 2.0;

/// Atraso a mais a partir do qual pula direto (acelerar levaria minutos).
const _jumpAbove = 8.0;

/// Decide como voltar ao ponto ao vivo. [buffered]: segundos já baixados à
/// frente do que está na tela (o quanto o canal está atrás do ao vivo);
/// [target]: o atraso desejado; [speed]: a velocidade atual.
///
/// Atraso grande (o canal começou atrás ou ficou travado): pula para perto
/// do ao vivo. Atraso pequeno: acelera 5% até chegar ao alvo (meio segundo
/// de folga para não ficar alternando).
SyncStep liveSyncStep({
  required double buffered,
  required double target,
  required double speed,
}) {
  final extra = buffered - target;
  if (extra > _jumpAbove) return SyncStep(seekBy: extra);
  if (speed > 1.0) {
    return extra > 0.5 ? const SyncStep(speed: catchUpSpeed) : const SyncStep();
  }
  return extra > _speedUpAbove
      ? const SyncStep(speed: catchUpSpeed)
      : const SyncStep();
}

/// Números do canal tocando (para a tela de informações e o log).
@immutable
class LiveStats {
  const LiveStats({
    this.codec = '',
    this.hwdec = '',
    this.width = 0,
    this.height = 0,
    this.fps = 0,
    this.drops = 0,
    this.decoderDrops = 0,
    this.buffered = 0,
    this.stalls = 0,
    this.jumps = 0,
    this.speed = 1.0,
    this.bitrateKbps = 0,
  });

  final String codec;

  /// Decodificador em uso ("no" = software).
  final String hwdec;
  final int width;
  final int height;
  final double fps;

  /// Quadros descartados na exibição e no decodificador.
  final int drops;
  final int decoderDrops;

  /// Segundos baixados à frente (atraso em relação ao ao vivo).
  final double buffered;

  /// Vezes que o vídeo parou esperando a rede.
  final int stalls;

  /// Vezes que pulou para o ao vivo.
  final int jumps;
  final double speed;
  final int bitrateKbps;

  String get decoder => hwdec.isEmpty || hwdec == 'no' ? 'software' : hwdec;

  /// Uma linha para o logcat (adb logcat -s flutter).
  String get line =>
      'codec=$codec ${width}x$height fps=${fps.toStringAsFixed(1)} '
      'dec=$decoder kbps=$bitrateKbps buf=${buffered.toStringAsFixed(1)} '
      'drops=$drops/$decoderDrops stalls=$stalls jumps=$jumps '
      'speed=${speed.toStringAsFixed(2)}';
}

/// Mantém o canal perto do ao vivo e mede a reprodução.
///
/// A cada segundo lê do mpv o buffer à frente: canal começando 20–30 s atrás
/// (HLS) ou que acumulou atraso a cada travada pula de volta para perto do ao
/// vivo; atraso pequeno se recupera acelerando 5% (o som não muda de tom).
class LiveSync extends ChangeNotifier {
  LiveSync(this._player, {void Function(String)? log})
    : _log = log ?? debugPrint;

  final Player _player;
  final void Function(String) _log;
  Timer? _timer;
  double? _target;
  String _label = '';
  LiveStats _stats = const LiveStats();
  bool _wasStalled = false;
  int _stalls = 0;
  int _jumps = 0;
  double _speed = 1.0;
  int _ticks = 0;
  bool _busy = false;

  /// Últimas leituras do buffer. Em HLS ele sobe em degraus a cada segmento
  /// que chega (dente de serra): o atraso de verdade é o mínimo da janela.
  final _recent = <double>[];

  LiveStats get stats => _stats;

  /// Começa a acompanhar um canal recém-aberto ([target] null: só mede).
  void start(String label, double? target) {
    _timer?.cancel();
    _target = target;
    _label = label;
    _stats = const LiveStats();
    _wasStalled = false;
    _stalls = 0;
    _jumps = 0;
    _speed = 1.0;
    _ticks = 0;
    _recent.clear();
    final p = _player.platform;
    if (p is NativePlayer) {
      p.setProperty('speed', '1.0').catchError((Object _) {});
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<String> _get(NativePlayer p, String name) async {
    try {
      return await p.getProperty(name, waitForInitialization: false);
    } catch (_) {
      return '';
    }
  }

  Future<void> _tick() async {
    final p = _player.platform;
    if (p is! NativePlayer || _busy) return;
    _busy = true;
    try {
      final buffered =
          double.tryParse(await _get(p, 'demuxer-cache-duration')) ?? 0;
      final stalled = await _get(p, 'paused-for-cache') == 'yes';
      final paused = await _get(p, 'pause') == 'yes';
      if (stalled && !_wasStalled) _stalls++;
      _wasStalled = stalled;
      if (stalled || paused) {
        _recent.clear();
      } else {
        _recent.add(buffered);
        if (_recent.length > syncWindow) _recent.removeAt(0);
      }

      final target = _target;
      if (target != null && _recent.length >= syncWindow ~/ 2) {
        final step = liveSyncStep(
          buffered: _recent.reduce(min),
          target: target,
          speed: _speed,
        );
        if (step.seekBy > 0) {
          _jumps++;
          _log(
            '[bbox-live] $_label pulando ${step.seekBy.toStringAsFixed(1)}s '
            'para o ao vivo',
          );
          _recent.clear();
          await p.command(['seek', step.seekBy.toStringAsFixed(2), 'relative']);
        }
        if (step.speed != _speed) {
          _speed = step.speed;
          await p.setProperty('speed', _speed.toString());
        }
      }

      _stats = LiveStats(
        codec: await _get(p, 'video-format'),
        hwdec: await _get(p, 'hwdec-current'),
        width: int.tryParse(await _get(p, 'width')) ?? 0,
        height: int.tryParse(await _get(p, 'height')) ?? 0,
        fps: double.tryParse(await _get(p, 'estimated-vf-fps')) ?? 0,
        drops: int.tryParse(await _get(p, 'frame-drop-count')) ?? 0,
        decoderDrops:
            int.tryParse(await _get(p, 'decoder-frame-drop-count')) ?? 0,
        buffered: buffered,
        stalls: _stalls,
        jumps: _jumps,
        speed: _speed,
        bitrateKbps:
            ((double.tryParse(await _get(p, 'video-bitrate')) ?? 0) / 1000)
                .round(),
      );
      if (_ticks++ % 10 == 0) _log('[bbox-live] $_label ${_stats.line}');
      notifyListeners();
    } catch (_) {
      // Player fechado no meio da leitura.
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
