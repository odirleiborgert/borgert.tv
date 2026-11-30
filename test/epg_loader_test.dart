import 'dart:convert';
import 'dart:io';

import 'package:bbox/core/channel.dart';
import 'package:bbox/core/epg/epg_loader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const guideXml = '''<tv>
<channel id="Band.br"><display-name>Band</display-name></channel>
<programme start="20261126200000 +0000" stop="20261126210000 +0000" channel="Band.br"><title>Jornal</title></programme>
</tv>''';

const channels = [
  Channel(
    number: 1,
    name: 'Band',
    url: 'u-band',
    group: 'G',
    tvgId: 'Band.br@SD',
  ),
];
final now = DateTime.utc(2026, 11, 26, 20, 30);

EpgLoader loader(int status, List<int> body) =>
    EpgLoader(MockClient((_) async => http.Response.bytes(body, status)));

Matcher msg(String m) =>
    throwsA(isA<EpgLoadException>().having((e) => e.message, 'message', m));

void main() {
  test('XML puro', () async {
    final g = await loader(
      200,
      utf8.encode(guideXml),
    ).load('http://g/e.xml', channels, now);
    expect(g.sourceUrl, 'http://g/e.xml');
    expect(g.fetchedAt, now);
    expect(g.nowFor('u-band', now)!.title, 'Jornal');
  });

  test('.gz', () async {
    final g = await loader(
      200,
      gzip.encode(utf8.encode(guideXml)),
    ).load('http://g/e.xml.gz', channels, now);
    expect(g.nowFor('u-band', now)!.title, 'Jornal');
  });

  test('404', () async {
    expect(
      loader(404, utf8.encode('x')).load('http://g', channels, now),
      msg('Não consegui baixar o guia'),
    );
  });

  test('HTML', () async {
    expect(
      loader(
        200,
        utf8.encode('<html><body>oi</body></html>'),
      ).load('http://g', channels, now),
      msg('Isso não parece um guia XMLTV'),
    );
  });

  test('gzip corrompido', () async {
    expect(
      loader(200, [0x1f, 0x8b, 1, 2, 3]).load('http://g', channels, now),
      msg('Isso não parece um guia XMLTV'),
    );
  });

  test('guia em ISO-8859-1 mantém acentos', () async {
    final bytes = latin1.encode(
      '<?xml version="1.0" encoding="ISO-8859-1"?><tv>'
      '<channel id="Band.br"><display-name>Band</display-name></channel>'
      '<programme start="20261126200000 +0000" stop="20261126210000 +0000" channel="Band.br">'
      '<title>Manhã</title></programme></tv>',
    );
    final g = await loader(200, bytes).load('http://g', channels, now);
    expect(g.nowFor('u-band', now)!.title, 'Manhã');
  });

  test('descrição longa é limitada a 300 caracteres', () async {
    final longDesc = 'x' * 1000;
    final bytes = utf8.encode(
      '<tv><channel id="Band.br"><display-name>Band</display-name></channel>'
      '<programme start="20261126200000 +0000" stop="20261126210000 +0000" channel="Band.br">'
      '<title>T</title><desc>$longDesc</desc></programme></tv>',
    );
    final g = await loader(200, bytes).load('http://g', channels, now);
    expect(g.nowFor('u-band', now)!.description!.length, 300);
  });

  test('guia chega em pedaços pequenos (gz cortado no meio)', () async {
    final gz = gzip.encode(utf8.encode(guideXml.replaceAll('Jornal', 'Manhã')));
    final l = EpgLoader(
      MockClient.streaming((req, _) async {
        final chunks = [
          for (var i = 0; i < gz.length; i += 7)
            gz.sublist(i, i + 7 > gz.length ? gz.length : i + 7),
        ];
        return http.StreamedResponse(Stream.fromIterable(chunks), 200);
      }),
    );
    final g = await l.load('http://g', channels, now);
    expect(g.nowFor('u-band', now)!.title, 'Manhã');
  });

  test('download que para no meio vira erro de download', () async {
    final l = EpgLoader(
      MockClient.streaming(
        (req, _) async => http.StreamedResponse(
          Stream<List<int>>.error(const SocketException('caiu')),
          200,
        ),
      ),
    );
    expect(
      l.load('http://g', channels, now),
      msg('Não consegui baixar o guia'),
    );
  });

  test('não deixa arquivo temporário para trás', () async {
    final dir = await Directory.systemTemp.createTemp('epgtest');
    addTearDown(() => dir.delete(recursive: true));
    final l = EpgLoader(
      MockClient((_) async => http.Response(guideXml, 200)),
      tempDir: () async => dir,
    );
    await l.load('http://g', channels, now);
    expect(dir.listSync(), isEmpty);
  });

  group('vários guias no mesmo campo', () {
    const two = [
      Channel(number: 1, name: 'Band', url: 'u-band', group: 'G'),
      Channel(number: 2, name: 'Globo', url: 'u-globo', group: 'G'),
    ];
    String guide(String id, String name, String title) =>
        '<tv><channel id="$id"><display-name>$name</display-name></channel>'
        '<programme start="20261126200000 +0000" stop="20261126210000 +0000" '
        'channel="$id"><title>$title</title></programme></tv>';

    test('splitEpgUrls', () {
      expect(splitEpgUrls(' http://a/1.xml, http://b/2.xml.gz ;http://c '), [
        'http://a/1.xml',
        'http://b/2.xml.gz',
        'http://c',
      ]);
    });

    test('junta os guias; o primeiro vence', () async {
      final asked = <String>[];
      final l = EpgLoader(
        MockClient((req) async {
          asked.add(req.url.toString());
          return http.Response(switch (req.url.path) {
            '/a.xml' => guide('Band.br', 'Band', 'Jornal A'),
            _ =>
              '<tv>'
                  '<channel id="Band.br"><display-name>Band</display-name></channel>'
                  '<channel id="Globo.br"><display-name>Globo</display-name></channel>'
                  '<programme start="20261126200000 +0000" stop="20261126210000 +0000" channel="Band.br"><title>Jornal B</title></programme>'
                  '<programme start="20261126200000 +0000" stop="20261126210000 +0000" channel="Globo.br"><title>Novela</title></programme>'
                  '</tv>',
          }, 200);
        }),
      );
      final g = await l.load('http://g/a.xml, http://g/b.xml', two, now);
      expect(g.sourceUrl, 'http://g/a.xml, http://g/b.xml');
      expect(g.nowFor('u-band', now)!.title, 'Jornal A');
      expect(g.nowFor('u-globo', now)!.title, 'Novela');
      expect(asked, ['http://g/a.xml', 'http://g/b.xml']);
    });

    test('um falha, o outro vale', () async {
      final l = EpgLoader(
        MockClient(
          (req) async => req.url.path == '/a.xml'
              ? http.Response('x', 404)
              : http.Response(guide('Globo.br', 'Globo', 'Novela'), 200),
        ),
      );
      final g = await l.load('http://g/a.xml,http://g/b.xml', two, now);
      expect(g.nowFor('u-globo', now)!.title, 'Novela');
    });

    test('todos falham: erro do primeiro', () async {
      final l = EpgLoader(
        MockClient(
          (req) async => req.url.path == '/a.xml'
              ? http.Response('x', 404)
              : http.Response('<html></html>', 200),
        ),
      );
      expect(
        l.load('http://g/a.xml http://g/b.xml', two, now),
        msg('Não consegui baixar o guia'),
      );
    });
  });
}
