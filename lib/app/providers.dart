import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../core/playlist_loader.dart';
import '../core/profiles.dart';
import '../core/storage.dart';
import '../core/xtream.dart';
import '../core/stream_check.dart';
import 'profile_providers.dart';
import 'vod_providers.dart';

/// Pasta principal do app (listas, guia, TMDB, perfis).
final baseDirProvider = FutureProvider<Directory>(
  (ref) => getApplicationSupportDirectory(),
);

/// Armazenamento do perfil ativo (compartilhados continuam na principal).
final storageProvider = FutureProvider<Storage>((ref) async {
  final base = await ref.watch(baseDirProvider.future);
  final id = ref.watch(effectiveProfileIdProvider);
  return Storage(base, profileDir: profileDirFor(base, id));
});

final playlistLoaderProvider = Provider<PlaylistLoader>(
  (ref) => PlaylistLoader(http.Client()),
);

/// Pergunta se o canal é protegido (DRM) antes de abrir no mpv.
final streamCheckProvider = Provider<StreamCheck>(
  (ref) => StreamCheck(http.Client()),
);

final xtreamClientProvider = Provider<XtreamClient>(
  (ref) => XtreamClient(http.Client()),
);

/// Uma lista por tipo: canais, filmes e séries, ou destaques.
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

/// Lista de destaques (títulos sorteados do Início e das abas).
final highlightsPlaylistProvider = playlistsProvider(PlaylistKind.highlights);

/// Há lista de filmes e séries? Sem esperar lê-la (uma lista enorme leva
/// meio minuto na TV Box): até ela ser lida, olha só se o arquivo existe.
/// Depois responde na hora, sem um quadro de atraso ao adicionar/remover.
final hasVodListProvider = Provider<AsyncValue<bool>>((ref) {
  final vod = ref.watch(vodPlaylistProvider);
  if (vod.hasValue) return AsyncData(vod.value != null);
  return ref.watch(_vodFileExistsProvider);
});

final _vodFileExistsProvider = FutureProvider<bool>(
  (ref) async =>
      (await ref.watch(storageProvider.future)).hasPlaylist(PlaylistKind.vod),
);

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
    final login = current.xtream;
    final loaded = login != null
        ? await _loadXtream(kind, login)
        : await ref.read(playlistLoaderProvider).fromUrl(current.source);
    final p = SavedPlaylist(
      source: current.source,
      channels: loaded.channels,
      updatedAt: DateTime.now(),
      epgUrl: current.epgUrl ?? loaded.epgUrl,
      xtream: login,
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

  /// Entra com um login Xtream: preenche esta lista e também a outra
  /// (canais ↔ filmes e séries), se ela estiver vazia.
  /// Lança [PlaylistLoadException] em caso de erro; o estado não muda.
  Future<void> addXtream(XtreamLogin login, {String? epgUrl}) async {
    final user = login.username.trim();
    if (user.isEmpty || login.password.isEmpty) {
      throw const PlaylistLoadException('Preencha o usuário e a senha');
    }
    final clean = XtreamLogin(
      server: normalizeXtreamServer(login.server),
      username: user,
      password: login.password,
    );
    await _save(clean.server, await _loadXtream(kind, clean), epgUrl, clean);
    if (kind == PlaylistKind.highlights) return;
    final other = kind == PlaylistKind.channels
        ? PlaylistKind.vod
        : PlaylistKind.channels;
    if (await ref.read(playlistsProvider(other).future) != null) return;
    try {
      final loaded = await _loadXtream(other, clean);
      await ref
          .read(playlistsProvider(other).notifier)
          ._save(clean.server, loaded, null, clean);
    } on PlaylistLoadException {
      // A outra lista é um bônus: falhar nela não desfaz esta.
    }
  }

  Future<LoadedPlaylist> _loadXtream(PlaylistKind k, XtreamLogin l) {
    final client = ref.read(xtreamClientProvider);
    return k == PlaylistKind.channels ? client.live(l) : client.vod(l);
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
    final x = current.xtream;
    final p = (clean == null || clean.isEmpty)
        ? (x != null && kind == PlaylistKind.channels
              // Lista Xtream: vazio = guia do próprio servidor.
              ? current.copyWith(epgUrl: x.epgUrl)
              : current.copyWith(clearEpgUrl: true))
        : current.copyWith(epgUrl: clean);
    await (await ref.read(storageProvider.future)).savePlaylist(p, kind);
    state = AsyncData(p);
  }

  Future<void> remove() async {
    await (await ref.read(storageProvider.future)).removePlaylist(kind);
    state = const AsyncData(null);
    if (kind == PlaylistKind.vod) ref.invalidate(xtreamEpisodesProvider);
  }

  Future<void> _save(
    String source,
    LoadedPlaylist loaded,
    String? typedEpg, [
    XtreamLogin? xtream,
  ]) async {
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
      xtream: xtream,
    );
    final storage = await ref.read(storageProvider.future);
    await storage.savePlaylist(p, kind);
    if (kind == PlaylistKind.vod) {
      // Lista nova: episódios guardados eram de outra conta/servidor.
      await storage.saveXtreamEpisodes(const {});
      ref.invalidate(xtreamEpisodesProvider);
    }
    state = AsyncData(p);
  }
}
