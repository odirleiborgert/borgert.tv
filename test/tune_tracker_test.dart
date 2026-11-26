import 'package:bbox/features/player/tune_tracker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('começa abrindo e vira tocando com vídeo', () {
    final t = TuneTracker()..start();
    expect(t.status, TuneStatus.opening);
    t.onVideoFrame();
    expect(t.status, TuneStatus.playing);
  });

  test('canal só de áudio conta como tocando', () {
    final t = TuneTracker()..start();
    t.onAudioProgress();
    expect(t.status, TuneStatus.playing);
  });

  test('erro ou timeout enquanto abre → falhou', () {
    final a = TuneTracker()..start();
    a.onError();
    expect(a.status, TuneStatus.failed);
    final b = TuneTracker();
    final gen = b.start();
    b.onTimeout(gen);
    expect(b.status, TuneStatus.failed);
  });

  test('vídeo chegando depois do erro limpa a falha', () {
    final t = TuneTracker()..start();
    t.onError();
    t.onVideoFrame();
    expect(t.status, TuneStatus.playing);
  });

  test('erro depois de tocar não derruba', () {
    final t = TuneTracker()..start();
    t.onVideoFrame();
    t.onError();
    expect(t.status, TuneStatus.playing);
  });

  test('timeout de sintonia antiga é ignorado', () {
    final t = TuneTracker();
    final old = t.start();
    t.start();
    t.onTimeout(old);
    expect(t.status, TuneStatus.opening);
  });
}
