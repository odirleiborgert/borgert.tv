import 'package:bbox/core/shows/show_link.dart';
import 'package:bbox/features/shows/youtube_player_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('youtubeEmbedUri', () {
    test('vídeo dentro da playlist começa nele', () {
      final u = youtubeEmbedUri(
        ShowLink.parse(
          'https://www.youtube.com/watch?v=u2ah9tWTkmk&list=PLHg022HMFzFCRq-5ZVR3hiiCkGPJ3Ur1D',
        ),
      );
      expect(u.host, 'www.youtube.com');
      expect(u.path, '/embed/u2ah9tWTkmk');
      expect(u.queryParameters['list'], 'PLHg022HMFzFCRq-5ZVR3hiiCkGPJ3Ur1D');
      expect(u.queryParameters['autoplay'], '1');
      expect(u.queryParameters['enablejsapi'], '1');
      expect(u.queryParameters['origin'], 'https://com.bbox.app');
    });

    test('vídeo avulso: sem list', () {
      final u = youtubeEmbedUri(
        ShowLink.parse('https://www.youtube.com/watch?v=Dhpwq1nMIT0'),
      );
      expect(u.path, '/embed/Dhpwq1nMIT0');
      expect(u.queryParameters.containsKey('list'), isFalse);
    });

    test('só a playlist: videoseries', () {
      final u = youtubeEmbedUri(
        ShowLink.parse('https://www.youtube.com/playlist?list=PLabcdefgh'),
      );
      expect(u.path, '/embed/videoseries');
      expect(u.queryParameters['list'], 'PLabcdefgh');
    });

    test('Referer identifica o app (o YouTube exige no embutido)', () {
      expect(kYoutubeEmbedReferer, 'https://com.bbox.app/');
    });
  });

  group('EmbedState.parse', () {
    test('string do JSON entre aspas (Android)', () {
      final s = EmbedState.parse(
        r'"{\"ready\":true,\"t\":12.5,\"d\":186.9,\"paused\":false,'
        r'\"ended\":false,\"err\":\"\",\"title\":\"Ordinary\",'
        r'\"idx\":2,\"n\":100,\"ad\":true}"',
      )!;
      expect(s.ready, isTrue);
      expect(s.position, 12.5);
      expect(s.duration, 186.9);
      expect(s.paused, isFalse);
      expect(s.title, 'Ordinary');
      expect(s.index, 2);
      expect(s.count, 100);
      expect(s.ad, isTrue);
      expect(s.error, isEmpty);
    });

    test('JSON direto e erro do player', () {
      final s = EmbedState.parse(
        '{"ready":false,"err":"Vídeo indisponível","paused":true}',
      )!;
      expect(s.error, 'Vídeo indisponível');
      expect(s.paused, isTrue);
      expect(s.index, -1);
    });

    test('lixo → null', () {
      expect(EmbedState.parse('null'), isNull);
      expect(EmbedState.parse('nada'), isNull);
    });

    test('copyWith troca só o pausado', () {
      final s = EmbedState.parse('{"t":3,"paused":false,"title":"x"}')!;
      final p = s.copyWith(paused: true);
      expect(p.paused, isTrue);
      expect(p.position, 3);
      expect(p.title, 'x');
    });
  });

  test('clockLabel', () {
    expect(clockLabel(const Duration(seconds: 65)), '1:05');
    expect(
      clockLabel(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
    expect(clockLabel(Duration.zero), '0:00');
  });
}
