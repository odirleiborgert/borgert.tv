import 'dart:io';

import 'package:bbox/core/channel.dart';
import 'package:bbox/core/channel_prefs.dart';
import 'package:bbox/core/parental.dart';
import 'package:bbox/core/playback_prefs.dart';
import 'package:bbox/core/profiles.dart';
import 'package:bbox/core/epg/epg_guide.dart';
import 'package:bbox/core/vod/favorites.dart';
import 'package:bbox/core/vod/watch_history.dart';
import 'package:bbox/core/storage.dart';

/// Storage em memória: testes de widget não podem fazer IO real.
class MemoryStorage extends Storage {
  MemoryStorage() : super(Directory('unused'));

  /// Atalho para a lista de canais.
  SavedPlaylist? playlist;
  SavedPlaylist? vod;
  SavedPlaylist? highlights;
  SavedPlaylist? shows;
  String? lastChannelUrl;
  EpgGuide? epg;

  @override
  Future<SavedPlaylist?> loadPlaylist([
    PlaylistKind kind = PlaylistKind.channels,
  ]) async => _get(kind);

  SavedPlaylist? _get(PlaylistKind kind) => switch (kind) {
    PlaylistKind.channels => playlist,
    PlaylistKind.vod => vod,
    PlaylistKind.highlights => highlights,
    PlaylistKind.shows => shows,
  };
  @override
  Future<void> savePlaylist(
    SavedPlaylist p, [
    PlaylistKind kind = PlaylistKind.channels,
  ]) async {
    switch (kind) {
      case PlaylistKind.channels:
        playlist = p;
      case PlaylistKind.vod:
        vod = p;
      case PlaylistKind.highlights:
        highlights = p;
      case PlaylistKind.shows:
        shows = p;
    }
  }

  @override
  Future<bool> hasPlaylist(PlaylistKind kind) async => _get(kind) != null;

  @override
  Future<void> removePlaylist(PlaylistKind kind) async {
    if (kind == PlaylistKind.highlights) {
      highlights = null;
      return;
    }
    if (kind == PlaylistKind.shows) {
      shows = null;
      return;
    }
    if (kind == PlaylistKind.vod) {
      vod = null;
      xtreamEpisodes = {};
      return;
    }
    playlist = null;
    lastChannelUrl = null;
    epg = null;
  }

  @override
  Future<String?> loadLastChannelUrl() async => lastChannelUrl;
  @override
  Future<void> saveLastChannelUrl(String url) async => lastChannelUrl = url;
  Favorites channelFavorites = Favorites.empty;
  @override
  Future<Favorites> loadChannelFavorites() async => channelFavorites;
  @override
  Future<void> saveChannelFavorites(Favorites f) async => channelFavorites = f;

  RecentChannels recentChannels = RecentChannels.empty;
  @override
  Future<RecentChannels> loadRecentChannels() async => recentChannels;
  @override
  Future<void> saveRecentChannels(RecentChannels r) async => recentChannels = r;

  WatchHistory history = WatchHistory.empty;
  int historySaves = 0;
  @override
  Future<WatchHistory> loadWatchHistory() async => history;
  @override
  Future<void> saveWatchHistory(WatchHistory h) async {
    historySaves++;
    history = h;
  }

  Favorites favorites = Favorites.empty;
  @override
  Future<Favorites> loadFavorites() async => favorites;
  @override
  Future<void> saveFavorites(Favorites f) async => favorites = f;

  Map<String, String> vodPrefs = {};
  @override
  Future<Map<String, String>> loadVodPrefs() async => {...vodPrefs};
  @override
  Future<void> saveVodPrefs(Map<String, String> prefs) async =>
      vodPrefs = {...prefs};
  Map<String, dynamic> tmdbCache = {};
  @override
  Future<Map<String, dynamic>> loadTmdbCache() async => tmdbCache;
  @override
  Future<void> saveTmdbCache(Map<String, dynamic> cache) async =>
      tmdbCache = cache;
  PlaybackPrefs playback = PlaybackPrefs.defaults;
  @override
  Future<PlaybackPrefs> loadPlayback() async => playback;
  @override
  Future<void> savePlayback(PlaybackPrefs p) async => playback = p;

  ParentalSettings parental = ParentalSettings.off;
  @override
  Future<ParentalSettings> loadParental() async => parental;
  @override
  Future<void> saveParental(ParentalSettings p) async => parental = p;

  Map<String, List<Channel>> xtreamEpisodes = {};
  @override
  Future<Map<String, List<Channel>>> loadXtreamEpisodes() async => {
    ...xtreamEpisodes,
  };
  @override
  Future<void> saveXtreamEpisodes(Map<String, List<Channel>> e) async =>
      xtreamEpisodes = {...e};
  @override
  Future<EpgGuide?> loadEpg() async => epg;
  @override
  Future<void> saveEpg(EpgGuide g) async => epg = g;
  @override
  Future<void> clear() async {
    playlist = null;
    vod = null;
    highlights = null;
    lastChannelUrl = null;
    epg = null;
  }
}

const sampleChannels = [
  Channel(number: 1, name: 'Esporte 1', url: 'http://e1', group: 'Esportes'),
  Channel(
    number: 2,
    name: 'Jornal',
    url: 'http://n1',
    group: 'Notícias',
    logo: 'http://falha/logo.png',
  ),
  Channel(number: 3, name: 'Esporte 2', url: 'http://e2', group: 'Esportes'),
];

/// Perfis em memória (sem arquivos).
class MemoryProfileStore extends ProfileStore {
  MemoryProfileStore([this.list = ProfileList.initial])
    : super(Directory('unused'));
  ProfileList list;
  final deleted = <String>[];

  @override
  Future<ProfileList> load() async => list;
  @override
  Future<void> save(ProfileList l) async => list = l;
  @override
  Future<void> deleteData(String id) async => deleted.add(id);
}
