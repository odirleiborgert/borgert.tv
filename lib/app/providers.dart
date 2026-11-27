import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../core/playlist_loader.dart';
import '../core/profiles.dart';
import '../core/storage.dart';
import 'profile_providers.dart';

/// Pasta principal do app (listas, guia, TMDB, perfis).
final baseDirProvider = FutureProvider<Directory>(
  (ref) => getApplicationSupportDirectory(),
);

/// Armazenamento do perfil ativo (compartilhados continuam na principal).
final storageProvider = FutureProvider<Storage>((ref) async {
  final base = await ref.watch(baseDirProvider.future);
  final id = ref.watch(activeProfileProvider) ?? kMainProfileId;
  return Storage(base, profileDir: profileDirFor(base, id));
});

final playlistLoaderProvider = Provider<PlaylistLoader>(
  (ref) => PlaylistLoader(http.Client()),
);

/// Uma lista por tipo: canais ou filmes e séries.
final playlistsProvider =
    AsyncNotifierProvider.family<
      PlaylistNotifier,
      SavedPlaylist?,
      PlaylistKind
    >(PlaylistNotifier.new);

/// Lista de canais (ao vivo + guia).
final playlistProvider = playlistsProvider(PlaylistKind.channels);

/// Lista de filmes e séries.
final vodPlaylistProvider = playlistsProvider(PlaylistKind.vod);

class PlaylistNotifier extends AsyncNotifier<SavedPlaylist?> {
  PlaylistNotifier(this.kind);
  final PlaylistKind kind;

  @override
  Future<SavedPlaylist?> build() async =>
      (await ref.read(storageProvider.future)).loadPlaylist(kind);

  /// Baixa de novo uma lista de link. Lista de arquivo: nada a fazer.
  /// Em erro lança [PlaylistLoadException] e mantém a lista anterior.
  /// O guia atual é mantido; só usa o da lista nova se não havia nenhum.
  Future<void> reload() async {
    final current = state.value ?? await future;
    if (current == null || current.isFile) return;
    final loaded = await ref
        .read(playlistLoaderProvider)
        .fromUrl(current.source);
    final p = SavedPlaylist(
      source: current.source,
      channels: loaded.channels,
      updatedAt: DateTime.now(),
      epgUrl: current.epgUrl ?? loaded.epgUrl,
    );
    await (await ref.read(storageProvider.future)).savePlaylist(p, kind);
    state = AsyncData(p);
  }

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
    await (await ref.read(storageProvider.future)).savePlaylist(p, kind);
    state = AsyncData(p);
  }

  Future<void> remove() async {
    await (await ref.read(storageProvider.future)).removePlaylist(kind);
    state = const AsyncData(null);
  }

  Future<void> _save(
    String source,
    LoadedPlaylist loaded,
    String? typedEpg,
  ) async {
    final typed = typedEpg?.trim();
    final p = SavedPlaylist(
      source: source,
      channels: loaded.channels,
      updatedAt: DateTime.now(),
      epgUrl: kind != PlaylistKind.channels
          ? null
          : (typed != null && typed.isNotEmpty)
          ? typed
          : loaded.epgUrl,
    );
    await (await ref.read(storageProvider.future)).savePlaylist(p, kind);
    state = AsyncData(p);
  }
}
