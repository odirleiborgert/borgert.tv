import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'channel.dart';
import 'channel_prefs.dart';
import 'epg/epg_guide.dart';
import 'parental.dart';
import 'playback_prefs.dart';
import 'vod/favorites.dart';
import 'vod/title_parser.dart';
import 'vod/vod_catalog.dart';
import 'vod/watch_history.dart';
import 'xtream.dart';

class SavedPlaylist {
  const SavedPlaylist({
    required this.source,
    required this.channels,
    required this.updatedAt,
    this.epgUrl,
    this.xtream,
    this.catalog,
  });

  /// URL ou caminho do arquivo de onde a lista veio.
  final String source;
  final List<Channel> channels;
  final DateTime updatedAt;

  /// Endereço do guia XMLTV (da lista ou digitado), se houver.
  final String? epgUrl;

  /// Login Xtream de onde a lista veio (null = M3U).
  final XtreamLogin? xtream;

  /// Catálogo de filmes e séries já montado na leitura da lista gravada
  /// (não é gravado). null = montar a partir de [channels].
  final VodCatalog? catalog;

  /// Veio de um arquivo (não dá para baixar de novo).
  bool get isFile {
    if (xtream != null) return false;
    final s = source.toLowerCase();
    return !(s.startsWith('http://') || s.startsWith('https://'));
  }

  SavedPlaylist withChannels(List<Channel> channels, {VodCatalog? catalog}) =>
      SavedPlaylist(
        source: source,
        channels: channels,
        updatedAt: updatedAt,
        epgUrl: epgUrl,
        xtream: xtream,
        catalog: catalog,
      );

  SavedPlaylist copyWith({String? epgUrl, bool clearEpgUrl = false}) =>
      SavedPlaylist(
        source: source,
        channels: channels,
        updatedAt: updatedAt,
        epgUrl: clearEpgUrl ? null : (epgUrl ?? this.epgUrl),
        xtream: xtream,
        catalog: catalog,
      );

  Map<String, dynamic> toJson() => {
    'source': source,
    if (epgUrl != null) 'epgUrl': epgUrl,
    if (xtream != null) 'xtream': xtream!.toJson(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'channels': [for (final c in channels) c.toJson()],
  };

  factory SavedPlaylist.fromJson(Map<String, dynamic> j) => SavedPlaylist(
    source: j['source'] as String,
    updatedAt: DateTime.parse(j['updatedAt'] as String),
    epgUrl: j['epgUrl'] as String?,
    xtream: j['xtream'] == null
        ? null
        : XtreamLogin.fromJson(j['xtream'] as Map<String, dynamic>),
    channels: [
      for (final c in j['channels'] as List)
        Channel.fromJson(c as Map<String, dynamic>),
    ],
  );
}

/// Tipos de lista: canais, filmes e séries, destaques (uma lista pequena
/// de onde saem os títulos sorteados do Início e das abas — o catálogo
/// completo pode levar mais de um minuto para montar numa TV Box) e shows
/// (vídeos e playlists, quase sempre do YouTube, da aba Shows).
enum PlaylistKind {
  channels,
  vod,
  highlights,
  shows;

  /// Lista de filmes e séries (monta catálogo na leitura).
  bool get isVod => this == vod || this == highlights;
}

/// Guarda as listas, o último canal e o guia em arquivos dentro de [dir].
class Storage {
  Storage(this.dir, {Directory? profileDir}) : profileDir = profileDir ?? dir;

  /// Pasta principal: listas, guia e cache do TMDB (compartilhados).
  final Directory dir;

  /// Pasta do perfil: progresso, favoritos, recentes, último canal.
  final Directory profileDir;

  File get _legacyPlaylist => File('${dir.path}/playlist.json');
  File _playlistFile(PlaylistKind k) =>
      File('${dir.path}/playlist_${k.name}.json');

  /// Completa quando todas as gravações pendentes terminaram.
  Future<void> get idle => _queue;
  File get _lastChannel => File('${profileDir.path}/last_channel.txt');
  File get _epg => File('${dir.path}/epg.json');

  Future<SavedPlaylist?> loadPlaylist([
    PlaylistKind kind = PlaylistKind.channels,
  ]) async {
    try {
      final f = _playlistFile(kind);
      if (await f.exists()) {
        // Lido em fluxo noutro isolate; volta sem cópia. Filmes e séries:
        // o catálogo já vem montado de lá.
        final (p, titles) = await compute(_readPlaylistFile, (
          f.path,
          kind.isVod,
        ));
        if (titles != null) {
          // Gravada sem os títulos lidos (versão antiga ou lista nova):
          // grava com eles, e a próxima abertura não refaz a leitura.
          _savePlaylist(p, kind, titles).ignore();
        }
        return p;
      }
      // Versão antiga tinha uma lista só (playlist.json) = canais.
      if (kind == PlaylistKind.channels && await _legacyPlaylist.exists()) {
        final p = await _decodePlaylistMaybeAsync(
          await _legacyPlaylist.readAsString(),
        );
        await savePlaylist(p, kind);
        await _legacyPlaylist.delete();
        return p;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Existe lista gravada desse tipo (sem lê-la).
  Future<bool> hasPlaylist(PlaylistKind kind) async =>
      await _playlistFile(kind).exists() ||
      (kind == PlaylistKind.channels && await _legacyPlaylist.exists());

  /// [titles]: [encodeTitle] de cada item, na ordem (filmes e séries).
  Future<void> savePlaylist(
    SavedPlaylist p, [
    PlaylistKind kind = PlaylistKind.channels,
  ]) => _savePlaylist(p, kind, null);

  Future<void> _savePlaylist(
    SavedPlaylist p,
    PlaylistKind kind,
    List<List<Object>>? titles,
  ) async {
    final target = _playlistFile(kind);
    final next = _queue.then((_) async {
      await target.parent.create(recursive: true);
      final tmp = File('${target.path}.tmp');
      await _writePlaylistLines(tmp, p, titles);
      await tmp.rename(target.path);
    });
    _queue = next.catchError((_) {});
    return next;
  }

  /// Remove uma lista. Canais leva junto o guia e o último canal.
  Future<void> removePlaylist(PlaylistKind kind) async {
    await idle;
    final files = [
      _playlistFile(kind),
      if (kind == PlaylistKind.channels) ...[
        _legacyPlaylist,
        _epg,
        _lastChannel,
      ],
      if (kind == PlaylistKind.vod) _xtreamEpisodes,
    ];
    for (final f in files) {
      if (await f.exists()) await f.delete();
    }
  }

  Future<String?> loadLastChannelUrl() async {
    try {
      if (!await _lastChannel.exists()) return null;
      final s = (await _lastChannel.readAsString()).trim();
      return s.isEmpty ? null : s;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLastChannelUrl(String url) =>
      _writeAtomic(_lastChannel, url);

  File get _progress => File('${profileDir.path}/progress.json');
  File get _channelFavorites =>
      File('${profileDir.path}/favorites_channels.json');
  File get _recentChannels => File('${profileDir.path}/recent_channels.json');

  Future<Favorites> loadChannelFavorites() async {
    try {
      if (!await _channelFavorites.exists()) return Favorites.empty;
      return Favorites.fromJson(
        jsonDecode(await _channelFavorites.readAsString()),
      );
    } catch (_) {
      return Favorites.empty;
    }
  }

  Future<void> saveChannelFavorites(Favorites f) =>
      _writeAtomic(_channelFavorites, jsonEncode(f.toJson()));

  Future<RecentChannels> loadRecentChannels() async {
    try {
      if (!await _recentChannels.exists()) return RecentChannels.empty;
      return RecentChannels.fromJson(
        jsonDecode(await _recentChannels.readAsString()),
      );
    } catch (_) {
      return RecentChannels.empty;
    }
  }

  Future<void> saveRecentChannels(RecentChannels r) =>
      _writeAtomic(_recentChannels, jsonEncode(r.toJson()));

  File get _favorites => File('${profileDir.path}/favorites_vod.json');

  /// Onde parou em cada filme/episódio.
  Future<WatchHistory> loadWatchHistory() async {
    try {
      if (!await _progress.exists()) return WatchHistory.empty;
      return WatchHistory.fromJson(
        jsonDecode(await _progress.readAsString()) as Map<String, dynamic>,
      );
    } catch (_) {
      return WatchHistory.empty;
    }
  }

  Future<void> saveWatchHistory(WatchHistory h) =>
      _writeAtomic(_progress, jsonEncode(h.toJson()));

  Future<Favorites> loadFavorites() async {
    try {
      if (!await _favorites.exists()) return Favorites.empty;
      return Favorites.fromJson(jsonDecode(await _favorites.readAsString()));
    } catch (_) {
      return Favorites.empty;
    }
  }

  Future<void> saveFavorites(Favorites f) =>
      _writeAtomic(_favorites, jsonEncode(f.toJson()));

  File get _tmdbCache => File('${dir.path}/tmdb_cache.json');
  File get _vodPrefs => File('${profileDir.path}/vod_prefs.json');

  /// Versão preferida por título (chave → rótulo).
  Future<Map<String, String>> loadVodPrefs() async {
    try {
      if (!await _vodPrefs.exists()) return {};
      return Map<String, String>.from(
        jsonDecode(await _vodPrefs.readAsString()) as Map,
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> saveVodPrefs(Map<String, String> prefs) =>
      _writeAtomic(_vodPrefs, jsonEncode(prefs));

  /// Cache do TMDB (chave → dados ou null = "não encontrado").
  Future<Map<String, dynamic>> loadTmdbCache() async {
    try {
      if (!await _tmdbCache.exists()) return {};
      final text = await _tmdbCache.readAsString();
      return text.length > _bigText
          ? await compute(_decodeMap, text)
          : _decodeMap(text);
    } catch (_) {
      return {};
    }
  }

  Future<void> saveTmdbCache(Map<String, dynamic> cache) =>
      _writeAtomic(_tmdbCache, jsonEncode(cache));

  File get _playback => File('${dir.path}/playback.json');

  /// Ajustes de reprodução da casa (sem arquivo ou inválido = padrões).
  Future<PlaybackPrefs> loadPlayback() async {
    try {
      if (!await _playback.exists()) return PlaybackPrefs.defaults;
      return PlaybackPrefs.fromJson(_decodeMap(await _playback.readAsString()));
    } catch (_) {
      return PlaybackPrefs.defaults;
    }
  }

  Future<void> savePlayback(PlaybackPrefs p) =>
      _writeAtomic(_playback, jsonEncode(p.toJson()));

  File get _parental => File('${dir.path}/parental.json');

  /// Controle parental da casa (sem arquivo = desligado).
  Future<ParentalSettings> loadParental() async {
    try {
      if (!await _parental.exists()) return ParentalSettings.off;
      return ParentalSettings.fromJson(
        _decodeMap(await _parental.readAsString()),
      );
    } catch (_) {
      return ParentalSettings.off;
    }
  }

  Future<void> saveParental(ParentalSettings p) =>
      _writeAtomic(_parental, jsonEncode(p.toJson()));

  File get _xtreamEpisodes => File('${dir.path}/xtream_episodes.json');

  /// Episódios já baixados das séries Xtream (id da série → episódios).
  Future<Map<String, List<Channel>>> loadXtreamEpisodes() async {
    try {
      if (!await _xtreamEpisodes.exists()) return {};
      final j = _decodeMap(await _xtreamEpisodes.readAsString());
      return {
        for (final e in j.entries)
          e.key: [
            for (final c in e.value as List)
              Channel.fromJson(c as Map<String, dynamic>),
          ],
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> saveXtreamEpisodes(Map<String, List<Channel>> episodes) =>
      _writeAtomic(
        _xtreamEpisodes,
        jsonEncode({
          for (final e in episodes.entries)
            e.key: [for (final c in e.value) c.toJson()],
        }),
      );

  Future<EpgGuide?> loadEpg() async {
    try {
      if (!await _epg.exists()) return null;
      // Guias grandes: decodifica fora da UI.
      return await compute(_decodeEpg, await _epg.readAsString());
    } catch (_) {
      return null;
    }
  }

  Future<void> saveEpg(EpgGuide g) async =>
      _writeAtomic(_epg, await compute(_encodeEpg, g));

  List<File> get _personal => [
    _progress,
    _favorites,
    _channelFavorites,
    _recentChannels,
    _lastChannel,
    _vodPrefs,
  ];

  /// Apaga só os dados pessoais deste perfil (e a pasta, se for própria).
  Future<void> deleteProfileData() async {
    await idle;
    for (final f in _personal) {
      if (await f.exists()) await f.delete();
    }
    if (profileDir.path != dir.path && await profileDir.exists()) {
      await profileDir.delete(recursive: true);
    }
  }

  Future<void> clear() async {
    await idle;
    for (final f in [
      _legacyPlaylist,
      _playlistFile(PlaylistKind.channels),
      _playlistFile(PlaylistKind.vod),
      _playlistFile(PlaylistKind.highlights),
      _playlistFile(PlaylistKind.shows),
      _lastChannel,
      _epg,
      _progress,
      _favorites,
      _channelFavorites,
      _recentChannels,
    ]) {
      if (await f.exists()) await f.delete();
    }
  }

  /// Gravações em fila: duas ao mesmo tempo no mesmo arquivo corrompiam o .tmp.
  Future<void> _queue = Future.value();

  Future<void> _writeAtomic(File target, String content) {
    final next = _queue.then((_) async {
      await target.parent.create(recursive: true);
      final tmp = File('${target.path}.tmp');
      await tmp.writeAsString(content, flush: true);
      await tmp.rename(target.path);
    });
    _queue = next.catchError((_) {});
    return next;
  }
}

EpgGuide _decodeEpg(String text) =>
    EpgGuide.fromJson(jsonDecode(text) as Map<String, dynamic>);

String _encodeEpg(EpgGuide g) => jsonEncode(g.toJson());

/// Acima disso (itens ou caracteres), leitura/gravação vai para outro isolate.
const _bigText = 512 * 1024;

SavedPlaylist _decodePlaylist(String text) =>
    SavedPlaylist.fromJson(jsonDecode(text) as Map<String, dynamic>);

/// Formato 2 da lista gravada: 1ª linha = cabeçalho JSON (sem os canais),
/// depois um canal por linha como array JSON. Gravado em partes e lido em
/// fluxo — listas de centenas de milhares de itens numa TV Box.
const _playlistFormat = 2;

/// Item 9 (filmes e séries): o título já lido, de [encodeTitle].
List<Object?> _channelRow(Channel c, [List<Object>? title]) {
  final row = <Object?>[
    c.number,
    c.name,
    c.url,
    c.group,
    c.logo,
    c.tvgId,
    c.userAgent,
    c.referrer,
    c.drm ? 1 : 0,
  ];
  while (row.length > 4 && (row.last == null || row.last == 0)) {
    row.removeLast();
  }
  if (title != null) {
    while (row.length < 9) {
      row.add(null);
    }
    row.add(title);
  }
  return row;
}

Future<void> _writePlaylistLines(
  File f,
  SavedPlaylist p,
  List<List<Object>>? titles,
) async {
  if (titles != null && titles.length != p.channels.length) titles = null;
  final sink = f.openWrite();
  try {
    final header = p.toJson()
      ..remove('channels')
      ..['format'] = _playlistFormat
      ..['count'] = p.channels.length;
    if (titles != null) header['titles'] = kTitleParserVersion;
    sink.writeln(jsonEncode(header));
    final buf = StringBuffer();
    for (var i = 0; i < p.channels.length; i++) {
      buf.writeln(jsonEncode(_channelRow(p.channels[i], titles?[i])));
      if (i % 2000 == 1999) {
        sink.write(buf);
        buf.clear();
        // Deixa a tela respirar entre as partes.
        await Future<void>.delayed(Duration.zero);
      }
    }
    sink.write(buf);
    await sink.flush();
  } finally {
    await sink.close();
  }
}

/// Lê a lista gravada (noutro isolate). [vod]: monta também o catálogo,
/// com os títulos já lidos gravados em cada linha; se o arquivo veio sem
/// eles, lê os nomes aqui e devolve os títulos para regravar.
Future<(SavedPlaylist, List<List<Object>>?)> _readPlaylistFile(
  (String, bool) args,
) async {
  final (path, vod) = args;
  final lines = File(path)
      .openRead()
      .transform(utf8.decoder)
      .transform(const LineSplitter());
  Map<String, dynamic>? header;
  final channels = <Channel>[];
  final shared = <String, String>{};
  String? one(Object? v) =>
      v == null ? null : shared.putIfAbsent(v as String, () => v);
  final catalog = vod ? VodCatalogBuilder() : null;
  List<List<Object>>? titles; // só quando o arquivo veio sem eles
  await for (final line in lines) {
    if (header == null) {
      final h = jsonDecode(line) as Map<String, dynamic>;
      // Formato antigo: o arquivo é um JSON só, numa linha.
      if (h['format'] != _playlistFormat) {
        return (SavedPlaylist.fromJson(h), null);
      }
      header = h;
      continue;
    }
    if (line.isEmpty) continue;
    final r = jsonDecode(line) as List;
    final c = Channel(
      number: r[0] as int,
      name: r[1] as String,
      url: r[2] as String,
      group: one(r[3])!,
      logo: r.length > 4 ? one(r[4]) : null,
      tvgId: r.length > 5 ? r[5] as String? : null,
      userAgent: r.length > 6 ? one(r[6]) : null,
      referrer: r.length > 7 ? one(r[7]) : null,
      drm: r.length > 8 && r[8] == 1,
    );
    channels.add(c);
    if (catalog != null) {
      // Títulos de um analisador antigo: lê os nomes de novo (e regrava).
      var t = r.length > 9 && header['titles'] == kTitleParserVersion
          ? decodeTitle(c.name, r[9])
          : null;
      if (t == null) {
        t = parseTitle(c.name);
        if (channels.length == 1) titles = [];
      }
      titles?.add(encodeTitle(c.name, t));
      catalog.add(c, t);
    }
  }
  if (header == null) throw const FormatException('lista vazia');
  final p = SavedPlaylist.fromJson({...header, 'channels': const []})
      .withChannels(channels, catalog: catalog?.build());
  return (p, titles);
}

Future<SavedPlaylist> _decodePlaylistMaybeAsync(String text) async =>
    text.length > _bigText
    ? compute(_decodePlaylist, text)
    : _decodePlaylist(text);

Map<String, dynamic> _decodeMap(String text) =>
    jsonDecode(text) as Map<String, dynamic>;
