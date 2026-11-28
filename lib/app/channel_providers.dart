import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/channel.dart';
import '../core/channel_prefs.dart';
import '../core/storage.dart';
import '../core/vod/favorites.dart';
import 'hero_provider.dart';
import 'parental_providers.dart';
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
  final all = await ref.watch(channelsProvider.future);
  final f = await ref.watch(channelFavoritesProvider.future);
  return channelsForKeys(all, f.keys);
});

/// Até 5 canais sorteados para a fileira "Ao vivo" do Início. O sorteio fica
/// o mesmo enquanto a lista de canais não muda (não troca a cada rebuild).
final liveSampleProvider = FutureProvider<List<Channel>>((ref) async {
  final all = await ref.watch(channelsProvider.future);
  final rnd = ref.read(randomProvider);
  return ([...all]..shuffle(rnd)).take(5).toList();
});

final recentChannelListProvider = FutureProvider<List<Channel>>((ref) async {
  final all = await ref.watch(channelsProvider.future);
  final r = await ref.watch(recentChannelsProvider.future);
  return channelsForKeys(all, r.keys);
});
