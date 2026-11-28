import 'dart:io';

import 'package:bbox/core/playlist_loader.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/vod/vod_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// Mede memória e tempo do caminho do app com uma lista real grande
/// (importar arquivo → gravar → montar catálogo → ler de novo).
/// Não roda sem o arquivo:
/// flutter test test/real/lista_grande_real_test.dart --dart-define=LISTA=C:/caminho.m3u8
void main() {
  test('lista grande', () async {
    const path = String.fromEnvironment('LISTA');
    if (path.isEmpty || !File(path).existsSync()) return;
    int mb() => ProcessInfo.currentRss ~/ (1024 * 1024);
    final sw = Stopwatch()..start();
    final rss0 = mb();
    void log(String s) =>
        // ignore: avoid_print
        print('$s · ${sw.elapsedMilliseconds} ms · RSS +${mb() - rss0} MB');

    final loaded = await PlaylistLoader(http.Client()).fromFile(path);
    log('importou ${loaded.channels.length} itens');
    final dir = Directory.systemTemp.createTempSync('lista');
    final storage = Storage(dir);
    await storage.savePlaylist(
      SavedPlaylist(
        source: path,
        channels: loaded.channels,
        updatedAt: DateTime.now(),
      ),
      PlaylistKind.vod,
    );
    log(
      'gravou ${File('${dir.path}/playlist_vod.json').lengthSync() ~/ (1024 * 1024)} MB',
    );
    final catalog = await buildCatalogAsync(loaded.channels);
    log(
      'catálogo: ${catalog.movies.length} filmes, ${catalog.series.length} séries',
    );
    final back = await storage.loadPlaylist(PlaylistKind.vod);
    log('leu de novo ${back!.channels.length} itens');
    dir.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
