import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../core/channel.dart';
import '../core/playlist_loader.dart';
import '../core/storage.dart';

final storageProvider = FutureProvider<Storage>(
  (ref) async => Storage(await getApplicationSupportDirectory()),
);

final playlistLoaderProvider = Provider<PlaylistLoader>(
  (ref) => PlaylistLoader(http.Client()),
);

final playlistProvider =
    AsyncNotifierProvider<PlaylistNotifier, SavedPlaylist?>(PlaylistNotifier.new);

class PlaylistNotifier extends AsyncNotifier<SavedPlaylist?> {
  @override
  Future<SavedPlaylist?> build() async =>
      (await ref.read(storageProvider.future)).loadPlaylist();

  /// Lança [PlaylistLoadException] em caso de erro; o estado não muda.
  Future<void> addFromUrl(String url) async {
    final channels = await ref.read(playlistLoaderProvider).fromUrl(url);
    await _save(url.trim(), channels);
  }

  Future<void> addFromFile(String path) async {
    final channels = await ref.read(playlistLoaderProvider).fromFile(path);
    await _save(path, channels);
  }

  Future<void> remove() async {
    await (await ref.read(storageProvider.future)).clear();
    state = const AsyncData(null);
  }

  Future<void> _save(String source, List<Channel> channels) async {
    final p = SavedPlaylist(
        source: source, channels: channels, updatedAt: DateTime.now());
    await (await ref.read(storageProvider.future)).savePlaylist(p);
    state = AsyncData(p);
  }
}
