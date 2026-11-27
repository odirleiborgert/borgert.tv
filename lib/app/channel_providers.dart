import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/channel.dart';
import '../core/channel_prefs.dart';
import '../core/storage.dart';
import '../core/vod/favorites.dart';
import 'providers.dart';

/// Canais favoritos (chaves), mais recente primeiro.
final channelFavoritesProvider =
    AsyncNotifierProvider<ChannelFavoritesNotifier, Favorites>(
      ChannelFavoritesNotifier.new,
    );

class ChannelFavoritesNotifier extends AsyncNotifier<Favorites> {
  late Storage _storage;

  @override
  Future<Favorites> build() async {
    _storage = await ref.watch(storageProvider.future);
    return _storage.loadChannelFavorites();
  }

  Future<void> toggle(Channel c) async {
    final next = (state.value ?? await future).toggle(channelKey(c));
    state = AsyncData(next);
    await _storage.saveChannelFavorites(next);
  }
}

/// Últimos canais assistidos.
final recentChannelsProvider =
    AsyncNotifierProvider<RecentChannelsNotifier, RecentChannels>(
      RecentChannelsNotifier.new,
    );

class RecentChannelsNotifier extends AsyncNotifier<RecentChannels> {
  late Storage _storage;

  @override
  Future<RecentChannels> build() async {
    _storage = await ref.watch(storageProvider.future);
    return _storage.loadRecentChannels();
  }

  Future<void> touch(Channel c) async {
    final next = (state.value ?? await future).touch(channelKey(c));
    state = AsyncData(next);
    await _storage.saveRecentChannels(next);
  }
}

final favoriteChannelsProvider = FutureProvider<List<Channel>>((ref) async {
  final p = await ref.watch(playlistProvider.future);
  final f = await ref.watch(channelFavoritesProvider.future);
  return p == null ? const [] : channelsForKeys(p.channels, f.keys);
});

final recentChannelListProvider = FutureProvider<List<Channel>>((ref) async {
  final p = await ref.watch(playlistProvider.future);
  final r = await ref.watch(recentChannelsProvider.future);
  return p == null ? const [] : channelsForKeys(p.channels, r.keys);
});
