import 'dart:io';

import 'package:bbox/app/hero_provider.dart';
import 'package:bbox/app/parental_providers.dart';
import 'package:bbox/app/profile_providers.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/app/watch_providers.dart';
import 'package:bbox/core/playlist_loader.dart';
import 'package:bbox/core/storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// Mede o que trocar de perfil custa com uma lista real grande.
/// flutter test test/real/perfis_lista_grande_real_test.dart --dart-define=LISTA=C:/caminho.m3u8
void main() {
  test('trocar de perfil com lista grande', () async {
    const path = String.fromEnvironment('LISTA');
    if (path.isEmpty || !File(path).existsSync()) return;
    int mb() => ProcessInfo.currentRss ~/ (1024 * 1024);
    final sw = Stopwatch()..start();
    void log(String s) =>
        // ignore: avoid_print
        print('$s · ${sw.elapsedMilliseconds} ms · RSS ${mb()} MB');

    final base = Directory.systemTemp.createTempSync('perfis_grande');
    addTearDown(() => base.deleteSync(recursive: true));
    final loaded = await PlaylistLoader(http.Client()).fromFile(path);
    await Storage(base).savePlaylist(
      SavedPlaylist(
        source: path,
        channels: loaded.channels,
        updatedAt: DateTime.now(),
      ),
      PlaylistKind.vod,
    );
    log('lista gravada');

    final c = ProviderContainer(
      overrides: [
        baseDirProvider.overrideWith((ref) async => base),
        heroBudgetProvider.overrideWithValue(Duration.zero),
      ],
    );
    addTearDown(c.dispose);
    var rawBuilds = 0;
    c.listen(rawVodCatalogProvider, (_, n) {
      if (n.hasValue) rawBuilds++;
    });
    // O que o Início mantém vivo.
    final watched = [
      vodCatalogProvider,
      homeHeroProvider,
      continueAllProvider,
      favoriteVodProvider,
      channelsProvider,
    ];
    for (final p in watched) {
      c.listen(p, (_, _) {});
    }
    Future<void> settle(String what) async {
      final t = sw.elapsedMilliseconds;
      for (final p in watched) {
        await c.read(p.future);
      }
      log('$what: ${sw.elapsedMilliseconds - t} ms');
    }

    await settle('abrir (catálogo)');
    final notifier = c.read(profilesProvider.notifier);
    await c.read(profilesProvider.future);
    final ids = <String>[];
    for (var i = 0; i < 3; i++) {
      ids.add((await notifier.add('P$i', i))!.id);
    }
    ids.add((await notifier.add('Kids', 4, kids: true))!.id);
    await settle('4 perfis criados');
    await c.read(activeProfileProvider.notifier).select(ids.first);
    await settle('entrou num perfil comum');
    await c.read(activeProfileProvider.notifier).select(ids.last);
    await settle('entrou no infantil');
    await c.read(activeProfileProvider.notifier).select(ids[1]);
    await settle('voltou para comum');
    log('catálogo bruto montado $rawBuilds vez(es)');
  }, timeout: const Timeout(Duration(minutes: 15)));
}
