import 'package:bbox/app/providers.dart';
import 'package:bbox/core/playlist_loader.dart';
import 'package:bbox/core/storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

const m3uA = '#EXTINF:-1,Canal A\nhttp://a\n';
const m3uB = '#EXTINF:-1,Canal B\nhttp://b\n#EXTINF:-1,Canal C\nhttp://c\n';

class Env {
  Env() {
    container = ProviderContainer(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        playlistLoaderProvider.overrideWithValue(
          PlaylistLoader(MockClient((_) async => http.Response(body, status))),
        ),
      ],
    );
  }
  final storage = MemoryStorage();
  late final ProviderContainer container;
  String body = m3uA;
  int status = 200;
}

void main() {
  test('adicionar vod não altera canais', () async {
    final e = Env()
      ..storage.playlist = SavedPlaylist(
        source: 'c',
        channels: sampleChannels,
        updatedAt: DateTime(2026),
      );
    addTearDown(e.container.dispose);
    await e.container
        .read(vodPlaylistProvider.notifier)
        .addFromUrl('http://lista/vod.m3u');
    expect(e.storage.vod!.channels.single.name, 'Canal A');
    expect(e.storage.playlist!.channels, sampleChannels);
    expect((await e.container.read(playlistProvider.future))!.source, 'c');
  });

  test('reload troca o conteúdo e a data', () async {
    final e = Env();
    addTearDown(e.container.dispose);
    final n = e.container.read(vodPlaylistProvider.notifier);
    await e.container.read(vodPlaylistProvider.future);
    await n.addFromUrl('http://lista/vod.m3u');
    final before = e.storage.vod!.updatedAt;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    e.body = m3uB;
    await n.reload();
    expect(e.storage.vod!.channels.map((c) => c.name), ['Canal B', 'Canal C']);
    expect(e.storage.vod!.updatedAt.isAfter(before), isTrue);
  });

  test('reload com erro lança e mantém a lista anterior', () async {
    final e = Env();
    addTearDown(e.container.dispose);
    final n = e.container.read(vodPlaylistProvider.notifier);
    await e.container.read(vodPlaylistProvider.future);
    await n.addFromUrl('http://lista/vod.m3u');
    e.status = 404;
    await expectLater(n.reload(), throwsA(isA<PlaylistLoadException>()));
    expect(e.storage.vod!.channels.single.name, 'Canal A');
    expect(
      e.container.read(vodPlaylistProvider).value!.channels.single.name,
      'Canal A',
    );
  });

  test('reload mantém o guia digitado se a lista não traz url-tvg', () async {
    final e = Env();
    addTearDown(e.container.dispose);
    final n = e.container.read(playlistProvider.notifier);
    await e.container.read(playlistProvider.future);
    await n.addFromUrl('http://lista/c.m3u', epgUrl: 'http://meu/guia.xml');
    await n.reload();
    expect(e.storage.playlist!.epgUrl, 'http://meu/guia.xml');
  });

  test('reload de lista de arquivo não faz nada', () async {
    final e = Env()
      ..storage.vod = SavedPlaylist(
        source: r'C:\listas\f.m3u',
        channels: sampleChannels,
        updatedAt: DateTime(2026),
      );
    addTearDown(e.container.dispose);
    await e.container.read(vodPlaylistProvider.future);
    expect(e.storage.vod!.isFile, isTrue);
    await e.container.read(vodPlaylistProvider.notifier).reload();
    expect(e.storage.vod!.channels, sampleChannels);
  });

  test('remover vod mantém canais', () async {
    final e = Env()
      ..storage.playlist = SavedPlaylist(
        source: 'c',
        channels: sampleChannels,
        updatedAt: DateTime(2026),
      )
      ..storage.vod = SavedPlaylist(
        source: 'v',
        channels: sampleChannels,
        updatedAt: DateTime(2026),
      );
    addTearDown(e.container.dispose);
    await e.container.read(vodPlaylistProvider.future);
    await e.container.read(vodPlaylistProvider.notifier).remove();
    expect(e.storage.vod, isNull);
    expect(e.storage.playlist, isNotNull);
  });
}
