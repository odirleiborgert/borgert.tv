import 'dart:async';

import 'package:bbox/core/vod/vod_catalog.dart';
import 'package:bbox/features/player/playable.dart';
import 'package:bbox/features/player/vod_session.dart';
import 'package:flutter_test/flutter_test.dart';

const m = Duration(minutes: 1);
const src = VodSource(url: 'http://v/1', label: 'Original');

(VodSession, List<Duration>) make({Future<Playable?> Function()? next}) {
  final saved = <Duration>[];
  final s = VodSession(
    item: Playable(title: 'T', source: src, progressKey: 'k', next: next),
    record: ({
      required key,
      required position,
      required duration,
      required url,
      seriesKey,
    }) => saved.add(position),
  );
  return (s, saved);
}

void main() {
  test(
    'fim antes da hora (queda de rede) salva a posição real e não encerra',
    () {
      final (s, saved) = make(next: () async => null);
      expect(s.completed(m * 35, m * 110), EndAction.none);
      expect(saved, [m * 35]);
      s.finish(m * 36, m * 110);
      expect(saved.last, m * 36, reason: 'ao sair grava de novo');
    },
  );

  test('fim de verdade: marca visto e mostra o próximo; sem próximo volta', () {
    final (s, saved) = make(next: () async => null);
    expect(s.completed(m * 109, m * 110), EndAction.showNext);
    expect(saved, [m * 110]);
    s.finish(m * 1, m * 110);
    expect(saved, [m * 110], reason: 'não sobrescreve o visto ao sair');
    final (s2, _) = make();
    expect(s2.completed(m * 110, m * 110), EndAction.back);
  });

  test('voltou a assistir depois do fim: volta a salvar ao sair', () {
    final (s, saved) = make();
    s.completed(m * 110, m * 110);
    s.resumed();
    s.finish(m * 50, m * 110);
    expect(saved.last, m * 50);
  });

  test('sem chave ou sem duração não salva', () {
    final saved = <Duration>[];
    final s = VodSession(
      item: const Playable(title: 'T', source: src),
      record: ({
        required key,
        required position,
        required duration,
        required url,
        seriesKey,
      }) => saved.add(position),
    );
    s.save(m, m * 10);
    final (s2, saved2) = make();
    s2.save(m, Duration.zero);
    expect(saved, isEmpty);
    expect(saved2, isEmpty);
  });

  test('próximo episódio: só uma troca mesmo com N duas vezes', () async {
    final gate = Completer<Playable?>();
    var calls = 0;
    final (s, _) = make(
      next: () {
        calls++;
        return gate.future;
      },
    );
    final a = s.takeNext();
    final b = s.takeNext();
    gate.complete(const Playable(title: 'E2', source: src));
    expect(await a, isNotNull);
    expect(await b, isNull);
    expect(calls, 1);
  });

  test('próximo que falha ou não existe libera nova tentativa', () async {
    var fail = true;
    final (s, _) = make(
      next: () async {
        if (fail) throw StateError('sem fontes');
        return const Playable(title: 'E2', source: src);
      },
    );
    expect(await s.takeNext(), isNull);
    fail = false;
    expect(await s.takeNext(), isNotNull);
  });
}
