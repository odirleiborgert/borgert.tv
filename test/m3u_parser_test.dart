import 'package:bbox/core/channel.dart';
import 'package:bbox/core/m3u_parser.dart';
import 'package:flutter_test/flutter_test.dart';

const _basic =
    '#EXTM3U\n'
    '#EXTINF:-1 tvg-id="a" tvg-logo="http://l/x.png" group-title="Esportes",Canal 1\n'
    'http://s/1.m3u8\n';

void main() {
  test('parseia atributos', () {
    expect(parseM3u(_basic), [
      const Channel(
        number: 1,
        name: 'Canal 1',
        url: 'http://s/1.m3u8',
        group: 'Esportes',
        logo: 'http://l/x.png',
        tvgId: 'a',
      ),
    ]);
  });

  test('BOM, CRLF e linhas em branco', () {
    final dirty = '﻿${_basic.replaceAll('\n', '\r\n\r\n')}';
    expect(parseM3u(dirty), parseM3u(_basic));
  });

  test('sem group-title vai para Outros', () {
    final c = parseM3u('#EXTM3U\n#EXTINF:-1,Sem grupo\nhttp://x\n').single;
    expect(c.group, kDefaultGroup);
    expect(c.group, 'Outros');
  });

  test('vírgula dentro de atributo', () {
    final c = parseM3u(
      '#EXTINF:-1 group-title="Filmes, Séries",Nome\nhttp://x\n',
    ).single;
    expect(c.group, 'Filmes, Séries');
    expect(c.name, 'Nome');
  });

  test('vírgula dentro do nome do canal', () {
    final c = parseM3u('#EXTINF:-1 group-title="G",Globo, SP HD\nhttp://x\n')
        .single;
    expect(c.name, 'Globo, SP HD');
    expect(c.group, 'G');
  });

  test('EXTVLCOPT user-agent e referrer', () {
    final c = parseM3u(
      '#EXTINF:-1,C\n'
      '#EXTVLCOPT:http-user-agent=UA\n'
      '#EXTVLCOPT:http-referrer=R\n'
      'http://x\n',
    ).single;
    expect(c.userAgent, 'UA');
    expect(c.referrer, 'R');
  });

  test('numera em ordem a partir de 1', () {
    final list = parseM3u('#EXTINF:-1,A\nhttp://a\n#EXTINF:-1,B\nhttp://b\n');
    expect(list.map((c) => c.number), [1, 2]);
    expect(list.map((c) => c.name), ['A', 'B']);
  });

  test('ignora EXTINF sem URL', () {
    final list = parseM3u('#EXTINF:-1,Sem url\n#EXTINF:-1,B\nhttp://b\n');
    expect(list.map((c) => c.name), ['B']);
    expect(list.single.number, 1);
  });

  test('lança M3uFormatException para HTML', () {
    expect(
      () => parseM3u('<html><body>404</body></html>'),
      throwsA(isA<M3uFormatException>()),
    );
  });

  test('toJson/fromJson ida e volta', () {
    final c = parseM3u(_basic).single;
    expect(Channel.fromJson(c.toJson()), c);
  });

  test('desempenho: 10 000 canais em menos de 1 s', () {
    final b = StringBuffer('#EXTM3U\n');
    for (var i = 0; i < 10000; i++) {
      b.write(
        '#EXTINF:-1 tvg-id="id$i" tvg-logo="http://l/$i.png" '
        'group-title="Grupo ${i % 50}",Canal $i\nhttp://s/$i.m3u8\n',
      );
    }
    final sw = Stopwatch()..start();
    final list = parseM3u(b.toString());
    sw.stop();
    expect(list.length, 10000);
    expect(sw.elapsedMilliseconds, lessThan(1000));
  });

  test('endereço do guia no cabeçalho', () {
    expect(
      epgUrlFromM3u(
        '#EXTM3U url-tvg="http://g/a.xml,http://g/b.xml"\n#EXTINF:-1,A\nhttp://a\n',
      ),
      'http://g/a.xml',
    );
    expect(
      epgUrlFromM3u('\uFEFF#EXTM3U x-tvg-url="http://g/c.xml.gz"\r\n'),
      'http://g/c.xml.gz',
    );
    expect(epgUrlFromM3u('#EXTM3U\n#EXTINF:-1,A\nhttp://a\n'), isNull);
    expect(
      epgUrlFromM3u('#EXTINF:-1 url-tvg="http://x",A\nhttp://a\n'),
      isNull,
    );
  });

  test('#KODIPROP com chave marca o canal como DRM (só ele)', () {
    final list = parseM3u(
      '#EXTM3U\n'
      '#EXTINF:-1,Premiere\n'
      '#KODIPROP:inputstream.adaptive.license_type=clearkey\n'
      '#KODIPROP:inputstream.adaptive.license_key=aa:bb\n'
      'https://x/cenc.mpd\n'
      '#EXTINF:-1,Band\n'
      'https://x/band.m3u8\n',
    );
    expect(list[0].drm, isTrue);
    expect(list[1].drm, isFalse);
    expect(Channel.fromJson(list[0].toJson()).drm, isTrue);
  });
}
