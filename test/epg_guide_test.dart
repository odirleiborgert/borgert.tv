import 'package:bbox/core/epg/epg_guide.dart';
import 'package:bbox/core/epg/programme.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime t(int h, [int m = 0, int d = 26]) => DateTime.utc(2026, 11, d, h, m);
Programme p(String title, DateTime s, DateTime e) =>
    Programme(start: s, stop: e, title: title);

final guide = EpgGuide(
  sourceUrl: 'http://g/epg.xml',
  fetchedAt: t(12),
  byChannel: {
    'u1': [
      p('Madrugada', t(23, 0, 25), t(1)),
      p('Manhã', t(8), t(12)),
      p('Jornal', t(20), t(21)),
      p('Especial', t(20, 30), t(21, 30)), // sobreposto
      p('Futebol', t(22), t(23, 59)),
      p('Amanhã', t(8, 0, 27), t(9, 0, 27)),
    ],
  },
);

void main() {
  test('agora e a seguir com sobreposição', () {
    expect(guide.nowFor('u1', t(20, 45))!.title, 'Especial');
    expect(guide.nextFor('u1', t(20, 45))!.title, 'Futebol');
    expect(guide.nowFor('u1', t(20, 10))!.title, 'Jornal');
  });

  test('buraco entre programas', () {
    expect(guide.nowFor('u1', t(15)), isNull);
    expect(guide.nextFor('u1', t(15))!.title, 'Jornal');
  });

  test('canal desconhecido', () {
    expect(guide.nowFor('x', t(20)), isNull);
    expect(guide.dayFor('x', t(20)), isEmpty);
  });

  test('dayFor pega o dia local, incluindo o que cruza a meia-noite', () {
    final day = guide
        .dayFor('u1', t(20).toLocal())
        .map((e) => e.title)
        .toList();
    expect(day, isNot(contains('Amanhã')));
    expect(day, contains('Jornal'));
  });

  test('isStale', () {
    expect(guide.isStale('http://g/epg.xml', t(23, 59)), isFalse);
    expect(guide.isStale('http://g/epg.xml', t(0, 1, 27)), isTrue);
    expect(guide.isStale('http://outro', t(13)), isTrue);
  });

  test('progresso', () {
    expect(progressOf(p('x', t(20), t(21)), t(20, 30)), 0.5);
    expect(progressOf(p('x', t(20), t(21)), t(22)), 1.0);
    expect(progressOf(p('x', t(20), t(21)), t(19)), 0.0);
  });

  test('JSON ida e volta', () {
    final back = EpgGuide.fromJson(guide.toJson());
    expect(back.sourceUrl, guide.sourceUrl);
    expect(back.fetchedAt, guide.fetchedAt);
    expect(back.byChannel['u1'], guide.byChannel['u1']);
  });

  test('upcomingFor devolve os próximos n depois do atual', () {
    expect(guide.upcomingFor('u1', t(20, 40), 3).map((x) => x.title), [
      'Futebol',
      'Amanhã',
    ]);
    expect(guide.upcomingFor('u1', t(9), 2).map((x) => x.title), [
      'Jornal',
      'Especial',
    ]);
    expect(guide.upcomingFor('nada', t(9), 3), isEmpty);
  });
}
