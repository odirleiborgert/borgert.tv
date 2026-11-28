import 'package:bbox/core/channel.dart';
import 'package:bbox/core/stream_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Channel ch(String url, {bool drm = false, String? referrer}) => Channel(
  number: 1,
  name: 'C',
  url: url,
  group: 'G',
  drm: drm,
  referrer: referrer,
);

const _protected = '''<?xml version="1.0"?>
<MPD><Period><AdaptationSet>
<ContentProtection schemeIdUri="urn:mpeg:dash:mp4protection:2011" value="cenc"/>
</AdaptationSet></Period></MPD>''';

const _open = '''<?xml version="1.0"?>
<MPD><Period><AdaptationSet><Representation id="1"/></AdaptationSet></Period></MPD>''';

void main() {
  test(
    'canal marcado com DRM na lista: não suportado, sem baixar nada',
    () async {
      var calls = 0;
      final check = StreamCheck(
        MockClient((_) async {
          calls++;
          return http.Response(_open, 200);
        }),
      );
      expect(
        await check.isUnsupported(ch('http://x/a.mpd', drm: true)),
        isTrue,
      );
      expect(calls, 0);
    },
  );

  test('MPD com ContentProtection: não suportado', () async {
    final check = StreamCheck(
      MockClient((_) async => http.Response(_protected, 200)),
    );
    expect(await check.isUnsupported(ch('https://x/live/cenc.mpd')), isTrue);
  });

  test('MPD aberto: suportado', () async {
    final check = StreamCheck(
      MockClient((_) async => http.Response(_open, 200)),
    );
    expect(await check.isUnsupported(ch('https://x/live/a.mpd?t=1')), isFalse);
  });

  test('HLS nem é consultado', () async {
    var calls = 0;
    final check = StreamCheck(
      MockClient((_) async {
        calls++;
        return http.Response(_protected, 200);
      }),
    );
    expect(await check.isUnsupported(ch('https://x/index.m3u8')), isFalse);
    expect(calls, 0);
  });

  test('falha ao baixar o MPD: deixa o player tentar', () async {
    final check = StreamCheck(
      MockClient((_) async => throw http.ClientException('sem rede')),
    );
    expect(await check.isUnsupported(ch('https://x/a.mpd')), isFalse);
  });

  test('manda o Referer do canal e guarda o resultado por link', () async {
    final seen = <String?>[];
    final check = StreamCheck(
      MockClient((r) async {
        seen.add(r.headers['Referer']);
        return http.Response(_protected, 200);
      }),
    );
    final c = ch('https://x/a.mpd', referrer: 'https://site/');
    expect(await check.isUnsupported(c), isTrue);
    expect(await check.isUnsupported(c), isTrue);
    expect(seen, ['https://site/']);
  });
}
