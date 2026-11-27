import 'package:bbox/app/channel_providers.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/core/channel_prefs.dart';
import 'package:bbox/core/storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

(ProviderContainer, MemoryStorage) make() {
  final storage = MemoryStorage()
    ..playlist = SavedPlaylist(
      source: 'l',
      channels: sampleChannels,
      updatedAt: DateTime(2026),
    );
  final c = ProviderContainer(
    overrides: [storageProvider.overrideWith((ref) async => storage)],
  );
  addTearDown(c.dispose);
  return (c, storage);
}

void main() {
  test('favoritar persiste e lista na ordem', () async {
    final (c, storage) = make();
    await c.read(channelFavoritesProvider.future);
    await c.read(channelFavoritesProvider.notifier).toggle(sampleChannels[0]);
    await c.read(channelFavoritesProvider.notifier).toggle(sampleChannels[2]);
    expect(storage.channelFavorites.keys, [
      channelKey(sampleChannels[2]),
      channelKey(sampleChannels[0]),
    ]);
    final list = await c.read(favoriteChannelsProvider.future);
    expect(list.map((x) => x.url), [
      sampleChannels[2].url,
      sampleChannels[0].url,
    ]);
    await c.read(channelFavoritesProvider.notifier).toggle(sampleChannels[2]);
    expect(
      (await c.read(favoriteChannelsProvider.future)).single.url,
      sampleChannels[0].url,
    );
  });

  test('recentes persistem e seguem a lista', () async {
    final (c, storage) = make();
    await c.read(recentChannelsProvider.future);
    await c.read(recentChannelsProvider.notifier).touch(sampleChannels[1]);
    await c.read(recentChannelsProvider.notifier).touch(sampleChannels[0]);
    expect(storage.recentChannels.keys.first, channelKey(sampleChannels[0]));
    final list = await c.read(recentChannelListProvider.future);
    expect(list.map((x) => x.url), [
      sampleChannels[0].url,
      sampleChannels[1].url,
    ]);
  });
}
