import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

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
  /// [epgUrl] digitado vence o endereço que vier na lista.
  Future<void> addFromUrl(String url, {String? epgUrl}) async {
    final loaded = await ref.read(playlistLoaderProvider).fromUrl(url);
    await _save(url.trim(), loaded, epgUrl);
  }

  Future<void> addFromFile(String path, {String? epgUrl}) async {
    final loaded = await ref.read(playlistLoaderProvider).fromFile(path);
    await _save(path, loaded, epgUrl);
  }

  /// Troca (ou remove, com null/vazio) o endereço do guia da lista atual.
  Future<void> setEpgUrl(String? url) async {
    final current = state.value;
    if (current == null) return;
    final clean = url?.trim();
    final p = (clean == null || clean.isEmpty)
        ? current.copyWith(clearEpgUrl: true)
        : current.copyWith(epgUrl: clean);
    await (await ref.read(storageProvider.future)).savePlaylist(p);
    state = AsyncData(p);
  }

  Future<void> remove() async {
    await (await ref.read(storageProvider.future)).clear();
    state = const AsyncData(null);
  }

  Future<void> _save(String source, LoadedPlaylist loaded, String? typedEpg) async {
    final typed = typedEpg?.trim();
    final p = SavedPlaylist(
      source: source,
      channels: loaded.channels,
      updatedAt: DateTime.now(),
      epgUrl: (typed != null && typed.isNotEmpty) ? typed : loaded.epgUrl,
    );
    await (await ref.read(storageProvider.future)).savePlaylist(p);
    state = AsyncData(p);
  }
}
