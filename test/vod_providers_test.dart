import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const vodItems = [
  Channel(
    number: 1,
    name: 'Sintel (2010) [Dublado]',
    url: 'http://v/1',
    group: 'Animação',
  ),
  Channel(
    number: 2,
    name: 'Sintel (2010) [Legendado]',
    url: 'http://v/2',
    group: 'Animação',
  ),
  Channel(number: 3, name: 'Dark S01E01', url: 'http://v/3', group: 'Séries'),
];

ProviderContainer container(MemoryStorage storage) => ProviderContainer(
  overrides: [
    storageProvider.overrideWith((ref) async => storage),
    tmdbTokenProvider.overrideWithValue(''),
  ],
);

void main() {
  test('sem lista de filmes → catálogo nulo', () async {
    final c = container(MemoryStorage());
    addTearDown(c.dispose);
    expect(await c.read(vodCatalogProvider.future), isNull);
  });

  test('catálogo montado e refeito quando a lista muda', () async {
    final storage = MemoryStorage()
      ..vod = SavedPlaylist(
        source: 'v',
        channels: vodItems,
        updatedAt: DateTime(2026),
      );
    final c = container(storage);
    addTearDown(c.dispose);
    final cat = await c.read(vodCatalogProvider.future);
    expect(cat!.movies.single.sources.length, 2);
    expect(cat.series.single.name, 'Dark');
    await c.read(vodPlaylistProvider.notifier).remove();
    expect(await c.read(vodCatalogProvider.future), isNull);
  });

  test('sem token, info do TMDB é nula', () async {
    final storage = MemoryStorage()
      ..vod = SavedPlaylist(
        source: 'v',
        channels: vodItems,
        updatedAt: DateTime(2026),
      );
    final c = container(storage);
    addTearDown(c.dispose);
    final cat = await c.read(vodCatalogProvider.future);
    expect(
      await c.read(movieInfoProvider(cat!.movies.single.key).future),
      isNull,
    );
    expect(
      await c.read(seriesInfoProvider(cat.series.single.key).future),
      isNull,
    );
  });

  test('versão preferida é salva e lida', () async {
    final storage = MemoryStorage();
    final c = container(storage);
    addTearDown(c.dispose);
    await c.read(preferredVersionProvider.future);
    await c
        .read(preferredVersionProvider.notifier)
        .choose('sintel|2010', 'Legendado');
    expect(c.read(preferredVersionProvider).value!['sintel|2010'], 'Legendado');
    final c2 = container(storage);
    addTearDown(c2.dispose);
    expect(
      (await c2.read(preferredVersionProvider.future))['sintel|2010'],
      'Legendado',
    );
  });

  test('ordem das fontes: preferida, Dublado, Legendado, resto', () {
    final labels = ['Original', 'Legendado · 4K', 'Dublado', 'Legendado'];
    expect(orderLabels(labels, null), [
      'Dublado',
      'Legendado · 4K',
      'Legendado',
      'Original',
    ]);
    expect(orderLabels(labels, 'Original').first, 'Original');
  });
}
