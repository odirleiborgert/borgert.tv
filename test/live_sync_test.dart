import 'package:bbox/features/player/live_sync.dart';
import 'package:bbox/features/player/player_keys.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SyncStep step(double buffered, {double speed = 1.0}) =>
      liveSyncStep(buffered: buffered, target: 8, speed: speed);

  test('perto do alvo: velocidade normal', () {
    expect(step(8), const SyncStep());
    expect(step(9.9), const SyncStep());
    expect(step(3), const SyncStep(), reason: 'abaixo do alvo não faz nada');
  });

  test('pouco atrasado: acelera até chegar ao alvo', () {
    expect(step(10.5), const SyncStep(speed: catchUpSpeed));
    // Já acelerando: continua até sobrar meio segundo.
    expect(step(9, speed: catchUpSpeed), const SyncStep(speed: catchUpSpeed));
    expect(step(8.4, speed: catchUpSpeed), const SyncStep());
  });

  test('muito atrasado (começou atrás ou travou): pula para o alvo', () {
    expect(step(28), const SyncStep(seekBy: 20));
    expect(step(16.5, speed: catchUpSpeed), const SyncStep(seekBy: 8.5));
    expect(step(16), const SyncStep(speed: catchUpSpeed));
  });

  test('LiveStats: software e linha do log', () {
    const s = LiveStats(
      codec: 'h264',
      hwdec: 'no',
      width: 1920,
      height: 1080,
      fps: 29.97,
      drops: 3,
      decoderDrops: 1,
      buffered: 7.25,
      stalls: 2,
      jumps: 1,
      bitrateKbps: 4500,
    );
    expect(s.decoder, 'software');
    expect(const LiveStats(hwdec: 'mediacodec').decoder, 'mediacodec');
    expect(
      s.line,
      'codec=h264 1920x1080 fps=30.0 dec=software kbps=4500 buf=7.3 '
      'drops=3/1 stalls=2 jumps=1 speed=1.00',
    );
  });

  test('Info e I abrem as informações no ao vivo', () {
    expect(actionFor(LogicalKeyboardKey.keyI), PlayerAction.stats);
    expect(actionFor(LogicalKeyboardKey.info), PlayerAction.stats);
  });
}
