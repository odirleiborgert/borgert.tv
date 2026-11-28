import 'dart:convert';

import 'package:bbox/core/vod/online_subtitles.dart';
import 'package:bbox/core/vod/skip_segments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Duration ms(int v) => Duration(milliseconds: v);

void main() {
  group('parseIntroDb', () {
    test('abertura, créditos sem fim e início nulo', () {
      final s = parseIntroDb({
        'tmdb_id': 603,
        'intro': [
          {'start_ms': null, 'end_ms': 40000},
        ],
        'credits': [
          {'start_ms': 7726802, 'end_ms': null},
        ],
      });
      expect(s, [
        SkipSegment(SkipKind.intro, Duration.zero, ms(40000)),
        SkipSegment(SkipKind.credits, ms(7726802), null),
      ]);
    });

    test('ignora trechos inválidos e abertura sem fim', () {
      final s = parseIntroDb({
        'intro': [
          {'start_ms': 5000, 'end_ms': 1000},
          {'start_ms': 5000, 'end_ms': null},
          {'start_ms': 'x', 'end_ms': 9000},
        ],
        'recap': [
          {'start_ms': 0, 'end_ms': 30000},
        ],
        'preview': 'nada',
      });
      expect(s, [SkipSegment(SkipKind.recap, Duration.zero, ms(30000))]);
    });
  });

  group('segmentAt', () {
    final segs = [
      SkipSegment(SkipKind.intro, ms(10000), ms(70000)),
      SkipSegment(SkipKind.credits, ms(3000000), null),
    ];
    const dur = Duration(seconds: 3600);

    test('dentro e fora', () {
      expect(segmentAt(segs, ms(9000), dur), isNull);
      expect(segmentAt(segs, ms(10000), dur)?.kind, SkipKind.intro);
      expect(segmentAt(segs, ms(60000), dur)?.kind, SkipKind.intro);
      expect(segmentAt(segs, ms(69000), dur), isNull); // últimos 2 s
      expect(segmentAt(segs, ms(3100000), dur)?.kind, SkipKind.credits);
    });

    test('sem duração não mostra nada', () {
      expect(segmentAt(segs, ms(20000), Duration.zero), isNull);
    });
  });

  test('IntroDbClient monta a URL do episódio e sobrevive a erro', () async {
    Uri? asked;
    final ok = IntroDbClient(
      MockClient((r) async {
        asked = r.url;
        return http.Response(
          jsonEncode({
            'intro': [
              {'start_ms': 1000, 'end_ms': 2000},
            ],
          }),
          200,
        );
      }),
    );
    final s = await ok.fetch(1399, season: 1, episode: 2);
    expect(
      asked.toString(),
      'https://api.theintrodb.org/v2/media?tmdb_id=1399&season=1&episode=2',
    );
    expect(s.single.kind, SkipKind.intro);

    final bad = IntroDbClient(MockClient((_) async => http.Response('x', 500)));
    expect(await bad.fetch(1), isEmpty);
    final broken = IntroDbClient(MockClient((_) async => throw Exception()));
    expect(await broken.fetch(1), isEmpty);
  });

  group('legendas online', () {
    test('filtra idiomas, ordena e limita a 4 por idioma', () {
      final subs = parseOnlineSubtitles({
        'subtitles': [
          {'url': 'e1', 'lang': 'eng'},
          {'url': 'g1', 'lang': 'ger'},
          for (var i = 1; i <= 6; i++) {'url': 'b$i', 'lang': 'pob'},
          {'url': 'b1', 'lang': 'pob'}, // repetida
          {'url': 'p1', 'lang': 'por'},
          {'lang': 'spa'},
        ],
      });
      expect(
        [for (final s in subs) s.url],
        ['b1', 'b2', 'b3', 'b4', 'p1', 'e1'],
      );
      expect(subs.first.label, 'Português (Brasil) · online 1');
      expect(subs[4].label, 'Português · online 1');
    });

    test('URL de filme e de episódio', () async {
      final asked = <String>[];
      final c = OnlineSubtitlesClient(
        MockClient((r) async {
          asked.add(r.url.toString());
          return http.Response('{"subtitles":[]}', 200);
        }),
      );
      await c.search('tt0133093');
      await c.search('tt0903747', season: 1, episode: 3);
      expect(asked, [
        'https://opensubtitles-v3.strem.io/subtitles/movie/tt0133093.json',
        'https://opensubtitles-v3.strem.io/subtitles/series/tt0903747:1:3.json',
      ]);
    });
  });
}
