import 'package:xml/xml_events.dart';
import 'package:bbox/core/epg/programme.dart';
import 'package:bbox/core/epg/xmltv_parser.dart';
import 'package:flutter_test/flutter_test.dart';

const xml = '''<?xml version="1.0" encoding="UTF-8"?>
<tv>
  <channel id="Band.br"><display-name>BR - Band</display-name><display-name>Band HD</display-name></channel>
  <channel id="Globo.br"><display-name>Globo</display-name></channel>
  <programme start="20261126210000 -0300" stop="20261126220000 -0300" channel="Band.br">
    <title lang="pt">Futebol</title>
  </programme>
  <programme start="20261126200000 -0300" stop="20261126210000 -0300" channel="Band.br">
    <title>Jornal da Band</title><desc>Notícias &amp; mais</desc>
  </programme>
  <programme start="20261120200000 -0300" stop="20261120210000 -0300" channel="Globo.br">
    <title>Antigo</title>
  </programme>
</tv>''';

final from = DateTime.utc(2026, 11, 26, 20);
final to = DateTime.utc(2026, 11, 28);

void main() {
  test('parseXmltvTime converte fuso para UTC', () {
    expect(
      parseXmltvTime('20261126200000 -0300'),
      DateTime.utc(2026, 11, 26, 23),
    );
    expect(
      parseXmltvTime('20261126200000 +0100'),
      DateTime.utc(2026, 11, 26, 19),
    );
    expect(parseXmltvTime('20261126200000'), DateTime.utc(2026, 11, 26, 20));
  });

  test('lê canais com vários nomes', () {
    final d = parseXmltv(xml, from: from, to: to);
    expect(d.channelNames['Band.br'], ['BR - Band', 'Band HD']);
    expect(d.channelNames['Globo.br'], ['Globo']);
  });

  test(
    'programas ordenados, entidades decodificadas, fora da janela descartados',
    () {
      final d = parseXmltv(xml, from: from, to: to);
      final band = d.programmes['Band.br']!;
      expect(band.map((p) => p.title), ['Jornal da Band', 'Futebol']);
      expect(
        band.first,
        Programme(
          start: DateTime.utc(2026, 11, 26, 23),
          stop: DateTime.utc(2026, 11, 27),
          title: 'Jornal da Band',
          description: 'Notícias & mais',
        ),
      );
      expect(d.programmes['Globo.br'], isNull);
    },
  );

  test('Programme toJson/fromJson', () {
    final p = parseXmltv(xml, from: from, to: to).programmes['Band.br']!.first;
    expect(Programme.fromJson(p.toJson()), p);
  });

  test('desempenho: 30 000 programas em menos de 2 s', () {
    final b = StringBuffer('<tv>');
    for (var c = 0; c < 300; c++) {
      b.write(
        '<channel id="C$c.br"><display-name>Canal $c</display-name></channel>',
      );
    }
    for (var i = 0; i < 30000; i++) {
      final h = (i ~/ 300) % 24;
      final hh = h.toString().padLeft(2, '0');
      b.write(
        '<programme start="20261127${hh}0000 +0000" stop="20261127${hh}5900 +0000" '
        'channel="C${i % 300}.br"><title>Programa $i</title><desc>Descrição $i</desc></programme>',
      );
    }
    b.write('</tv>');
    final sw = Stopwatch()..start();
    final d = parseXmltv(b.toString(), from: from, to: to);
    sw.stop();
    expect(d.programmes.length, 300);
    expect(sw.elapsedMilliseconds, lessThan(2000));
  });

  test('descarta títulos de preenchimento "No Data"', () {
    const x =
        '<tv><programme start="20261126200000 +0000" stop="20261126210000 +0000" channel="A">'
        '<title>No Data</title></programme></tv>';
    expect(parseXmltv(x, from: from, to: to).programmes['A'], isNull);
  });

  test(
    'leitor em fluxo: programas de canais fora do filtro nem são guardados',
    () {
      const xml = '''<tv>
<channel id="A"><display-name>Canal A</display-name></channel>
<channel id="B"><display-name>Canal B</display-name></channel>
<programme start="20261126200000 +0000" stop="20261126210000 +0000" channel="A"><title>Fica</title></programme>
<programme start="20261126200000 +0000" stop="20261126210000 +0000" channel="B"><title>Sai</title></programme>
</tv>''';
      Map<String, List<String>>? seen;
      final r = XmltvReader(
        from: from,
        to: to,
        select: (names) {
          seen = Map.of(names);
          return (id) => id == 'A';
        },
      );
      parseEvents(xml).forEach(r.add);
      final d = r.finish();
      expect(seen!.keys, ['A', 'B'], reason: 'filtro vê todos os canais');
      expect(d.programmes.keys, ['A']);
      expect(d.programmes['A']!.single.title, 'Fica');
    },
  );
}
