import 'dart:io';

import 'package:bbox/core/channel.dart';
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
      Channel(number: 1, name: 'A', url: 'http://a', group: 'G', logo: 'http://l'),
      Channel(number: 2, name: 'B', url: 'http://b', group: 'Outros', userAgent: 'UA'),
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
}
