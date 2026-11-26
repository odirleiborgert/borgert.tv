import 'package:bbox/core/playlist_loader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const m3u = '#EXTM3U\n#EXTINF:-1 group-title="G",Canal\nhttp://s/1\n';

PlaylistLoader loaderReturning(int status, String body) =>
    PlaylistLoader(MockClient((_) async => http.Response(body, status)));

void main() {
  test('200 + M3U válido → canais', () async {
    final list = await loaderReturning(200, m3u).fromUrl('http://lista/x.m3u');
    expect(list.channels.single.name, 'Canal');
    expect(list.epgUrl, isNull);
  });

  test('404 → mensagem de download', () async {
    expect(
      () => loaderReturning(404, 'not found').fromUrl('http://lista/x.m3u'),
      throwsA(
        isA<PlaylistLoadException>().having(
          (e) => e.message,
          'message',
          'Não consegui baixar essa lista',
        ),
      ),
    );
  });

  test('erro de rede → mensagem de download', () async {
    final loader = PlaylistLoader(
      MockClient((_) async => throw http.ClientException('sem rede')),
    );
    expect(
      () => loader.fromUrl('http://lista/x.m3u'),
      throwsA(
        isA<PlaylistLoadException>().having(
          (e) => e.message,
          'message',
          'Não consegui baixar essa lista',
        ),
      ),
    );
  });

  test('200 + HTML → não parece M3U', () async {
    expect(
      () =>
          loaderReturning(200, '<html>login</html>').fromUrl('http://lista/x'),
      throwsA(
        isA<PlaylistLoadException>().having(
          (e) => e.message,
          'message',
          'Isso não parece uma lista M3U',
        ),
      ),
    );
  });

  test('ftp:// → mensagem de link', () async {
    expect(
      () => loaderReturning(200, m3u).fromUrl('ftp://x'),
      throwsA(
        isA<PlaylistLoadException>().having(
          (e) => e.message,
          'message',
          'O link precisa começar com http:// ou https://',
        ),
      ),
    );
  });

  test('latin-1 não quebra o parse', () async {
    final loader = PlaylistLoader(
      MockClient(
        (_) async => http.Response.bytes([
          ...'#EXTINF:-1,Not'.codeUnits,
          0xED,
          ...'cias\nhttp://x\n'.codeUnits,
        ], 200),
      ),
    );
    final list = await loader.fromUrl('http://lista/x');
    expect(list.channels.single.url, 'http://x');
  });

  test('devolve o endereço do guia da lista', () async {
    final list = await loaderReturning(
      200,
      '#EXTM3U url-tvg="http://g/e.xml"\n$m3u',
    ).fromUrl('http://lista/x.m3u');
    expect(list.epgUrl, 'http://g/e.xml');
  });

  test('lista grande (20 000 itens) é lida', () async {
    final b = StringBuffer('#EXTM3U\n');
    for (var i = 0; i < 20000; i++) {
      b.write(
        '#EXTINF:-1 group-title="G${i % 40}",Filme $i (2020)\nhttp://v/$i.mp4\n',
      );
    }
    final list = await loaderReturning(
      200,
      b.toString(),
    ).fromUrl('http://lista/vod.m3u');
    expect(list.channels.length, 20000);
    expect(list.channels.last.name, 'Filme 19999 (2020)');
  });
}
