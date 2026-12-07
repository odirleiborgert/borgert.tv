import 'package:bbox/core/shows/show_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('vídeo dentro de playlist (watch?v=…&list=…)', () {
    final l = ShowLink.parse(
      'https://www.youtube.com/watch?v=u2ah9tWTkmk&list=PLHg022HMFzFCRq-5ZVR3hiiCkGPJ3Ur1D',
    );
    expect(l.isYoutube, isTrue);
    expect(l.isPlaylist, isTrue);
    expect(l.videoId, 'u2ah9tWTkmk');
    expect(l.playlistId, 'PLHg022HMFzFCRq-5ZVR3hiiCkGPJ3Ur1D');
    expect(l.thumbnail, 'https://i.ytimg.com/vi/u2ah9tWTkmk/hqdefault.jpg');
    expect(
      l.youtubeUrl,
      'https://www.youtube.com/watch?v=u2ah9tWTkmk&list=PLHg022HMFzFCRq-5ZVR3hiiCkGPJ3Ur1D',
    );
  });

  test('vídeo avulso (watch?v=…)', () {
    final l = ShowLink.parse(' https://www.youtube.com/watch?v=Dhpwq1nMIT0 ');
    expect(l.isYoutube, isTrue);
    expect(l.isPlaylist, isFalse);
    expect(l.youtubeUrl, 'https://www.youtube.com/watch?v=Dhpwq1nMIT0');
  });

  test('outros formatos do YouTube', () {
    expect(
      ShowLink.parse('https://youtu.be/Dhpwq1nMIT0?t=30').videoId,
      'Dhpwq1nMIT0',
    );
    expect(
      ShowLink.parse('https://m.youtube.com/watch?v=Dhpwq1nMIT0').videoId,
      'Dhpwq1nMIT0',
    );
    expect(
      ShowLink.parse('https://www.youtube.com/shorts/Dhpwq1nMIT0').videoId,
      'Dhpwq1nMIT0',
    );
    expect(
      ShowLink.parse('https://www.youtube.com/live/Dhpwq1nMIT0').videoId,
      'Dhpwq1nMIT0',
    );
    final pl = ShowLink.parse(
      'https://www.youtube.com/playlist?list=PLHg022HMFzFCRq-5ZVR3hiiCkGPJ3Ur1D',
    );
    expect(pl.videoId, isNull);
    expect(pl.isPlaylist, isTrue);
    expect(pl.thumbnail, isNull);
    expect(
      pl.youtubeUrl,
      'https://www.youtube.com/playlist?list=PLHg022HMFzFCRq-5ZVR3hiiCkGPJ3Ur1D',
    );
  });

  test('link direto não é YouTube', () {
    for (final u in [
      'http://servidor/show.mp4',
      'https://cdn.exemplo.com/live/index.m3u8',
      'https://www.youtube.com/channel/UCabc',
      'https://notyoutube.com/watch?v=Dhpwq1nMIT0',
    ]) {
      final l = ShowLink.parse(u);
      expect(l.isYoutube, isFalse, reason: u);
      expect(l.thumbnail, isNull, reason: u);
    }
  });
}
