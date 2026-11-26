import 'dart:io';

import 'package:bbox/core/channel.dart';
import 'package:bbox/core/epg/epg_guide.dart';
import 'package:bbox/core/epg/programme.dart';
import 'package:bbox/core/storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late Storage storage;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('bbox_test');
    storage = Storage(dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  final playlist = SavedPlaylist(
    source: 'http://lista/x.m3u',
    channels: const [
      Channel(
        number: 1,
        name: 'A',
        url: 'http://a',
        group: 'G',
        logo: 'http://l',
      ),
      Channel(
        number: 2,
        name: 'B',
        url: 'http://b',
        group: 'Outros',
        userAgent: 'UA',
      ),
    ],
    updatedAt: DateTime.utc(2026, 11, 26, 10),
  );

  test('lista: ida e volta preserva canais', () async {
    await storage.savePlaylist(playlist);
    final loaded = await storage.loadPlaylist();
    expect(loaded!.source, playlist.source);
    expect(loaded.channels, playlist.channels);
    expect(loaded.updatedAt, playlist.updatedAt);
  });

  test('sem arquivo → null', () async {
    expect(await storage.loadPlaylist(), isNull);
    expect(await storage.loadLastChannelUrl(), isNull);
  });

  test('JSON corrompido → null sem lançar', () async {
    File('${dir.path}/playlist.json').writeAsStringSync('{quebrado');
    expect(await storage.loadPlaylist(), isNull);
  });

  test('último canal: ida e volta', () async {
    await storage.saveLastChannelUrl('http://b');
    expect(await storage.loadLastChannelUrl(), 'http://b');
  });

  test('clear remove tudo', () async {
    await storage.savePlaylist(playlist);
    await storage.saveLastChannelUrl('http://b');
    await storage.clear();
    expect(await storage.loadPlaylist(), isNull);
    expect(await storage.loadLastChannelUrl(), isNull);
  });

  test('gravações simultâneas não falham e a última vence', () async {
    await Future.wait([
      for (var i = 0; i < 20; i++) storage.saveLastChannelUrl('http://c$i'),
    ]);
    expect(await storage.loadLastChannelUrl(), 'http://c19');
  });

  test('guia: ida e volta, ausente e corrompido', () async {
    expect(await storage.loadEpg(), isNull);
    final g = EpgGuide(
      sourceUrl: 'http://g',
      fetchedAt: DateTime.utc(2026),
      byChannel: {
        'u': [
          Programme(
            start: DateTime.utc(2026),
            stop: DateTime.utc(2026, 1, 1, 1),
            title: 'P',
          ),
        ],
      },
    );
    await storage.saveEpg(g);
    expect((await storage.loadEpg())!.byChannel['u']!.single.title, 'P');
    File('${dir.path}/epg.json').writeAsStringSync('{x');
    expect(await storage.loadEpg(), isNull);
  });

  test('SavedPlaylist: epgUrl opcional e compatível com arquivo antigo', () {
    final old = SavedPlaylist.fromJson({
      'source': 's',
      'updatedAt': '2026-11-26T10:00:00.000Z',
      'channels': [],
    });
    expect(old.epgUrl, isNull);
    final p = SavedPlaylist(
      source: 's',
      channels: const [],
      updatedAt: DateTime.utc(2026),
      epgUrl: 'http://g',
    );
    expect(SavedPlaylist.fromJson(p.toJson()).epgUrl, 'http://g');
  });

  group('por tipo', () {
    SavedPlaylist pl(String src) => SavedPlaylist(
      source: src,
      channels: const [],
      updatedAt: DateTime.utc(2026),
    );

    test('canais e vod são independentes', () async {
      await storage.savePlaylist(pl('c'), PlaylistKind.channels);
      await storage.savePlaylist(pl('v'), PlaylistKind.vod);
      expect((await storage.loadPlaylist(PlaylistKind.channels))!.source, 'c');
      expect((await storage.loadPlaylist(PlaylistKind.vod))!.source, 'v');
      expect(
        (await storage.loadPlaylist())!.source,
        'c',
        reason: 'padrão = canais',
      );
    });

    test('playlist.json antigo migra para canais', () async {
      File('${dir.path}/playlist.json').writeAsStringSync(
        '{"source":"velha","epgUrl":"http://g","updatedAt":"2026-11-26T10:00:00.000Z","channels":[]}',
      );
      final p = await storage.loadPlaylist(PlaylistKind.channels);
      expect(p!.source, 'velha');
      expect(p.epgUrl, 'http://g');
      await storage.idle;
      expect(File('${dir.path}/playlist.json').existsSync(), isFalse);
      expect(File('${dir.path}/playlist_channels.json').existsSync(), isTrue);
      expect(await storage.loadPlaylist(PlaylistKind.vod), isNull);
    });

    test('remover vod mantém canais, guia e último canal', () async {
      await storage.savePlaylist(pl('c'), PlaylistKind.channels);
      await storage.savePlaylist(pl('v'), PlaylistKind.vod);
      await storage.saveLastChannelUrl('http://b');
      await storage.saveEpg(
        EpgGuide(
          sourceUrl: 'g',
          fetchedAt: DateTime.utc(2026),
          byChannel: const {},
        ),
      );
      await storage.removePlaylist(PlaylistKind.vod);
      expect(await storage.loadPlaylist(PlaylistKind.vod), isNull);
      expect(await storage.loadPlaylist(PlaylistKind.channels), isNotNull);
      expect(await storage.loadLastChannelUrl(), 'http://b');
      expect(await storage.loadEpg(), isNotNull);
    });

    test('remover canais apaga guia e último canal, mantém vod', () async {
      await storage.savePlaylist(pl('c'), PlaylistKind.channels);
      await storage.savePlaylist(pl('v'), PlaylistKind.vod);
      await storage.saveLastChannelUrl('http://b');
      await storage.saveEpg(
        EpgGuide(
          sourceUrl: 'g',
          fetchedAt: DateTime.utc(2026),
          byChannel: const {},
        ),
      );
      await storage.removePlaylist(PlaylistKind.channels);
      expect(await storage.loadPlaylist(PlaylistKind.channels), isNull);
      expect(await storage.loadLastChannelUrl(), isNull);
      expect(await storage.loadEpg(), isNull);
      expect(await storage.loadPlaylist(PlaylistKind.vod), isNotNull);
    });
  });

  test('lista grande: ida e volta', () async {
    final big = SavedPlaylist(
      source: 'v',
      updatedAt: DateTime.utc(2026),
      channels: [
        for (var i = 0; i < 20000; i++)
          Channel(
            number: i + 1,
            name: 'Filme $i',
            url: 'http://v/$i.mp4',
            group: 'G',
          ),
      ],
    );
    await storage.savePlaylist(big, PlaylistKind.vod);
    final back = await storage.loadPlaylist(PlaylistKind.vod);
    expect(back!.channels.length, 20000);
    expect(back.channels[12345], big.channels[12345]);
  });
}
