import 'dart:convert';
import 'dart:io';

import 'package:bbox/core/m3u_parser.dart';
import 'package:bbox/core/vod/vod_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mede memória e tempo de uma lista real grande (não roda sem o arquivo).
/// flutter test test/real/lista_grande_real_test.dart --dart-define=LISTA=C:/caminho.m3u8
void main() {
  test('lista grande', () async {
    const path = String.fromEnvironment('LISTA');
    if (path.isEmpty || !File(path).existsSync()) return;
    int mb() => ProcessInfo.currentRss ~/ (1024 * 1024);
    final sw = Stopwatch()..start();
    final rss0 = mb();
    final text = utf8.decode(await File(path).readAsBytes());
    final channels = parseM3u(text);
    // ignore: avoid_print
    print('parse: ${channels.length} itens, ${sw.elapsedMilliseconds} ms, RSS ${mb() - rss0} MB');
    final catalog = buildCatalog(channels);
    // ignore: avoid_print
    print('catálogo: ${catalog.movies.length} filmes, ${catalog.series.length} séries, ${sw.elapsedMilliseconds} ms, RSS ${mb() - rss0} MB');
    final json = jsonEncode([for (final c in channels) c.toJson()]);
    // ignore: avoid_print
    print('json: ${json.length ~/ (1024 * 1024)} MB, ${sw.elapsedMilliseconds} ms, RSS pico ${mb() - rss0} MB');
  }, timeout: const Timeout(Duration(minutes: 10)));
}
