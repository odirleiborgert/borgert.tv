import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'channel.dart';
import 'playlist_loader.dart';

/// Marca, na lista de filmes e séries, uma série do Xtream (sem episódios).
const kXtreamSeriesScheme = 'xtream-series:';

const _badServer =
    'O servidor precisa ser um endereço, ex.: http://servidor:8080';
const _badLogin = 'Usuário ou senha incorretos';
const _unreachable = 'Não consegui falar com o servidor';
const _notXtream = 'Esse servidor não parece Xtream';

/// Servidor, usuário e senha de um provedor Xtream.
class XtreamLogin {
  const XtreamLogin({
    required this.server,
    required this.username,
    required this.password,
  });

  /// Esquema + host + porta, sem barra no fim (ex.: http://tv.com:8080).
  final String server;
  final String username;
  final String password;

  /// Para mostrar na tela: nunca inclui a senha.
  String get label => 'Xtream: ${Uri.parse(server).authority} · $username';

  /// Guia XMLTV do próprio servidor (leva a senha: nunca exibir).
  String get epgUrl => Uri.parse(server)
      .replace(
        path: '/xmltv.php',
        queryParameters: {'username': username, 'password': password},
      )
      .toString();

  Map<String, dynamic> toJson() => {
    'server': server,
    'username': username,
    'password': password,
  };

  factory XtreamLogin.fromJson(Map<String, dynamic> j) => XtreamLogin(
    server: j['server'] as String,
    username: j['username'] as String,
    password: j['password'] as String,
  );
}

/// Aceita o servidor digitado de forma solta e devolve esquema+host+porta.
String normalizeXtreamServer(String input) {
  var s = input.trim();
  if (s.isEmpty) throw const PlaylistLoadException(_badServer);
  if (!s.contains('://')) s = 'http://$s';
  final uri = Uri.tryParse(s);
  if (uri == null ||
      !(uri.scheme == 'http' || uri.scheme == 'https') ||
      uri.host.isEmpty) {
    throw const PlaylistLoadException(_badServer);
  }
  return '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
}

/// Fala com o `player_api.php` de um servidor Xtream.
class XtreamClient {
  XtreamClient(this._client);
  final http.Client _client;

  static const _short = Duration(seconds: 30);
  static const _long = Duration(seconds: 60);

  /// Canais ao vivo + endereço do guia do próprio servidor.
  Future<LoadedPlaylist> live(XtreamLogin l) async {
    await _checkLogin(l);
    final cats = _categories(await _get(l, 'get_live_categories', _short));
    final streams = _list(await _get(l, 'get_live_streams', _long));
    final channels = <Channel>[];
    for (final (i, s) in streams.indexed) {
      final id = _str(s['stream_id']);
      if (id == null) continue;
      channels.add(
        Channel(
          number: _int(s['num']) ?? i + 1,
          name: _str(s['name']) ?? 'Canal $id',
          url: _stream(l, 'live', id, 'ts'),
          group: cats[_str(s['category_id'])] ?? 'Outros',
          logo: _str(s['stream_icon']),
          tvgId: _str(s['epg_channel_id']),
        ),
      );
    }
    return LoadedPlaylist(channels: channels, epgUrl: l.epgUrl);
  }

  /// Filmes + marcadores de série (episódios vêm depois, por [episodes]).
  Future<LoadedPlaylist> vod(XtreamLogin l) async {
    await _checkLogin(l);
    final movieCats = _categories(await _get(l, 'get_vod_categories', _short));
    final movies = _list(await _get(l, 'get_vod_streams', _long));
    final seriesCats = _categories(
      await _get(l, 'get_series_categories', _short),
    );
    final series = _list(await _get(l, 'get_series', _long));
    final items = <Channel>[];
    for (final m in movies) {
      final id = _str(m['stream_id']);
      if (id == null) continue;
      items.add(
        Channel(
          number: items.length + 1,
          name: _str(m['name']) ?? 'Filme $id',
          url: _stream(l, 'movie', id, _str(m['container_extension']) ?? 'mp4'),
          group: movieCats[_str(m['category_id'])] ?? 'Outros',
          logo: _str(m['stream_icon']),
        ),
      );
    }
    for (final s in series) {
      final id = _str(s['series_id']);
      if (id == null) continue;
      items.add(
        Channel(
          number: items.length + 1,
          name: _str(s['name']) ?? 'Série $id',
          url: '$kXtreamSeriesScheme$id',
          group: seriesCats[_str(s['category_id'])] ?? 'Outros',
          logo: _str(s['cover']),
        ),
      );
    }
    return LoadedPlaylist(channels: items);
  }

  /// Episódios de uma série, já com o nome `<série> S01E02<suffix>`
  /// ([suffix] leva a versão, ex.: ` [Legendado]`).
  Future<List<Channel>> episodes(
    XtreamLogin l,
    String seriesId,
    String seriesName, {
    String suffix = '',
  }) async {
    final info = await _get(l, 'get_series_info', _short, {
      'series_id': seriesId,
    });
    if (info is! Map) throw const PlaylistLoadException(_notXtream);
    // Formas vistas: {"1": [eps]}, {"1": {"0": ep}}, [[eps]], [eps].
    final raw = info['episodes'];
    final groups = <(int?, Iterable<Object?>)>[];
    void addGroup(int? season, Object? g) {
      if (g is List) {
        groups.add((season, g));
      } else if (g is Map) {
        groups.add((season, g.values));
      }
    }

    if (raw is Map) {
      for (final e in raw.entries) {
        addGroup(_int(e.key), e.value);
      }
    } else if (raw is List) {
      if (raw.isNotEmpty && raw.every((x) => x is Map && x['id'] != null)) {
        groups.add((null, raw));
      } else {
        for (final g in raw) {
          addGroup(null, g);
        }
      }
    }
    final found = <(int, int, Channel)>[];
    for (final (groupSeason, group) in groups) {
      for (final e in group) {
        if (e is! Map) continue;
        final id = _str(e['id']);
        final season = _int(e['season']) ?? groupSeason;
        final number = _int(e['episode_num']);
        if (id == null || season == null || number == null) continue;
        final code =
            'S${season.toString().padLeft(2, '0')}'
            'E${number.toString().padLeft(2, '0')}';
        found.add((
          season,
          number,
          Channel(
            number: 0,
            name: '$seriesName $code$suffix',
            url: _stream(
              l,
              'series',
              id,
              _str(e['container_extension']) ?? 'mp4',
            ),
            group: '',
          ),
        ));
      }
    }
    found.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
    return [for (final f in found) f.$3];
  }

  Future<void> _checkLogin(XtreamLogin l) async {
    final r = await _get(l, null, _short);
    if (r is! Map || r['user_info'] is! Map) {
      throw const PlaylistLoadException(_notXtream);
    }
    if (_int((r['user_info'] as Map)['auth']) != 1) {
      throw const PlaylistLoadException(_badLogin);
    }
  }

  Future<Object?> _get(
    XtreamLogin l,
    String? action,
    Duration timeout, [
    Map<String, String> extra = const {},
  ]) async {
    final uri = Uri.parse(l.server).replace(
      path: '/player_api.php',
      queryParameters: {
        'username': l.username,
        'password': l.password,
        'action': ?action,
        ...extra,
      },
    );
    final http.Response res;
    try {
      res = await _client.get(uri).timeout(timeout);
    } catch (_) {
      throw const PlaylistLoadException(_unreachable);
    }
    if (res.statusCode != 200) throw const PlaylistLoadException(_unreachable);
    try {
      return res.bodyBytes.length > 512 * 1024
          ? await compute(_decode, res.bodyBytes)
          : _decode(res.bodyBytes);
    } catch (_) {
      throw const PlaylistLoadException(_notXtream);
    }
  }

  String _stream(XtreamLogin l, String kind, String id, String ext) =>
      '${l.server}/$kind/${Uri.encodeComponent(l.username)}/'
      '${Uri.encodeComponent(l.password)}/${Uri.encodeComponent(id)}.$ext';

  static Map<String, String> _categories(Object? json) => {
    for (final c in _list(json))
      ?_str(c['category_id']): _str(c['category_name']) ?? 'Outros',
  };

  static List<Map> _list(Object? json) {
    if (json is! List) return const [];
    return [
      for (final e in json)
        if (e is Map) e,
    ];
  }
}

Object? _decode(List<int> bytes) {
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    text = latin1.decode(bytes);
  }
  return jsonDecode(text);
}

String? _str(Object? v) {
  if (v == null) return null;
  final s = '$v'.trim();
  return s.isEmpty ? null : s;
}

int? _int(Object? v) => v is int ? v : int.tryParse('${v ?? ''}'.trim());
