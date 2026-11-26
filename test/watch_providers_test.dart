import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/app/watch_providers.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const items = [
  Channel(number: 1, name: 'Matrix (1999)', url: 'http://v/1', group: 'A'),
  Channel(number: 2, name: 'Dark S01E01', url: 'http://v/2', group: 'S'),
  Channel(number: 3, name: 'Dark S01E02', url: 'http://v/3', group: 'S'),
];

const m = Duration(minutes: 1);

(ProviderContainer, MemoryStorage) make() {
  final storage = MemoryStorage()
    ..vod = SavedPlaylist(
      source: 'v',
      channels: items,
      updatedAt: DateTime(2026),
    );
  final c = ProviderContainer(
    overrides: [
      storageProvider.overrideWith((ref) async => storage),
      tmdbTokenProvider.overrideWithValue(''),
    ],
  );
  addTearDown(c.dispose);
  return (c, storage);
}

void main() {
  test('record atualiza o estado e grava; flush grava o último', () async {
    final (c, storage) = make();
    await c.read(watchHistoryProvider.future);
    final n = c.read(watchHistoryProvider.notifier);
    for (var i = 1; i <= 50; i++) {
      n.record(
        key: 'matrix|1999',
        position: m * i,
        duration: m * 136,
        url: 'http://v/1',
      );
    }
    expect(
      c.read(watchHistoryProvider).value!['matrix|1999']!.position,
      m * 50,
    );
    await n.flush();
    expect(storage.historySaves, lessThanOrEqualTo(2));
    expect(storage.history['matrix|1999']!.position, m * 50);
  });

  test(
    'continuar filmes e séries cruzam com o catálogo; dismiss tira; clear zera',
    () async {
      final (c, _) = make();
      await c.read(watchHistoryProvider.future);
      final n = c.read(watchHistoryProvider.notifier);
      n.record(
        key: 'matrix|1999',
        position: m * 10,
        duration: m * 136,
        url: 'u',
      );
      n.record(
        key: 'dark|S01E01',
        position: m * 50,
        duration: m * 50,
        url: 'u',
        seriesKey: 'dark',
      );
      expect(
        (await c.read(continueMoviesProvider.future)).single.movie.name,
        'Matrix',
      );
      expect(
        (await c.read(continueSeriesProvider.future)).single.episode.episode,
        2,
      );
      n.dismiss('matrix|1999');
      expect(await c.read(continueMoviesProvider.future), isEmpty);
      await n.clear();
      expect(await c.read(continueSeriesProvider.future), isEmpty);
      expect(c.read(watchHistoryProvider).value!.entries, isEmpty);
    },
  );

  test('favoritos persistem e cruzam com o catálogo', () async {
    final (c, storage) = make();
    await c.read(favoritesProvider.future);
    await c.read(favoritesProvider.notifier).toggle('dark');
    await c.read(favoritesProvider.notifier).toggle('matrix|1999');
    expect(storage.favorites.keys, ['matrix|1999', 'dark']);
    expect((await c.read(favoriteMoviesProvider.future)).single.name, 'Matrix');
    expect((await c.read(favoriteSeriesProvider.future)).single.name, 'Dark');
  });
}
