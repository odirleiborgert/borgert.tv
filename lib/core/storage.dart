import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'channel.dart';
import 'epg/epg_guide.dart';

class SavedPlaylist {
  const SavedPlaylist({
    required this.source,
    required this.channels,
    required this.updatedAt,
    this.epgUrl,
  });

  /// URL ou caminho do arquivo de onde a lista veio.
  final String source;
  final List<Channel> channels;
  final DateTime updatedAt;

  /// Endereço do guia XMLTV (da lista ou digitado), se houver.
  final String? epgUrl;

  SavedPlaylist copyWith({String? epgUrl, bool clearEpgUrl = false}) => SavedPlaylist(
        source: source,
        channels: channels,
        updatedAt: updatedAt,
        epgUrl: clearEpgUrl ? null : (epgUrl ?? this.epgUrl),
      );

  Map<String, dynamic> toJson() => {
        'source': source,
        if (epgUrl != null) 'epgUrl': epgUrl,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'channels': [for (final c in channels) c.toJson()],
      };

  factory SavedPlaylist.fromJson(Map<String, dynamic> j) => SavedPlaylist(
        source: j['source'] as String,
        updatedAt: DateTime.parse(j['updatedAt'] as String),
        epgUrl: j['epgUrl'] as String?,
        channels: [
          for (final c in j['channels'] as List)
            Channel.fromJson(c as Map<String, dynamic>),
        ],
      );
}

/// Guarda a lista e o último canal em arquivos dentro de [dir].
class Storage {
  Storage(this.dir);
  final Directory dir;

  File get _playlist => File('${dir.path}/playlist.json');
  File get _lastChannel => File('${dir.path}/last_channel.txt');
  File get _epg => File('${dir.path}/epg.json');

  Future<SavedPlaylist?> loadPlaylist() async {
    try {
      if (!await _playlist.exists()) return null;
      final json = jsonDecode(await _playlist.readAsString());
      return SavedPlaylist.fromJson(json as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> savePlaylist(SavedPlaylist p) =>
      _writeAtomic(_playlist, jsonEncode(p.toJson()));

  Future<String?> loadLastChannelUrl() async {
    try {
      if (!await _lastChannel.exists()) return null;
      final s = (await _lastChannel.readAsString()).trim();
      return s.isEmpty ? null : s;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLastChannelUrl(String url) => _writeAtomic(_lastChannel, url);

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

  Future<void> clear() async {
    for (final f in [_playlist, _lastChannel, _epg]) {
      if (await f.exists()) await f.delete();
    }
  }

  /// Gravações em fila: duas ao mesmo tempo no mesmo arquivo corrompiam o .tmp.
  Future<void> _queue = Future.value();

  Future<void> _writeAtomic(File target, String content) {
    final next = _queue.then((_) async {
      await dir.create(recursive: true);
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
