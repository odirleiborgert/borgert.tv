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

  test('canal não suportado fica assim até a próxima sintonia', () {
    final t = TuneTracker();
    final gen = t.start();
    t.onUnsupported();
    expect(t.status, TuneStatus.unsupported);
    t.onTimeout(gen);
    t.onError();
    expect(t.status, TuneStatus.unsupported);
    t.start();
    expect(t.status, TuneStatus.opening);
  });

  test('mensagem de cada falha', () {
    expect(tuneMessage(TuneStatus.failed), 'Este canal não abriu');
    expect(tuneMessage(TuneStatus.unsupported), 'Canal não suportado');
    expect(tuneMessage(TuneStatus.playing), isNull);
    expect(tuneMessage(TuneStatus.opening), isNull);
  });
}
