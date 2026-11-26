import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'channel.dart';
import 'm3u_parser.dart';

class PlaylistLoadException implements Exception {
  const PlaylistLoadException(this.message);
  final String message;
  @override
  String toString() => message;
}

class LoadedPlaylist {
  const LoadedPlaylist({required this.channels, this.epgUrl});
  final List<Channel> channels;
  final String? epgUrl;
}

/// Baixa ou lê uma lista M3U e devolve os canais, com mensagens amigáveis.
class PlaylistLoader {
  PlaylistLoader(this._client);
  final http.Client _client;

  static const _badLink = 'O link precisa começar com http:// ou https://';
  static const _downloadFailed = 'Não consegui baixar essa lista';
  static const _notM3u = 'Isso não parece uma lista M3U';
  static const _fileFailed = 'Não consegui ler esse arquivo';

  Future<LoadedPlaylist> fromUrl(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      throw const PlaylistLoadException(_badLink);
    }
    final http.Response res;
    try {
      res = await _client.get(uri).timeout(const Duration(seconds: 30));
    } catch (_) {
      throw const PlaylistLoadException(_downloadFailed);
    }
    if (res.statusCode != 200) {
      throw const PlaylistLoadException(_downloadFailed);
    }
    return _parseMaybeAsync(res.bodyBytes);
  }

  Future<LoadedPlaylist> fromFile(String path) async {
    final List<int> bytes;
    try {
      bytes = await File(path).readAsBytes();
    } catch (_) {
      throw const PlaylistLoadException(_fileFailed);
    }
    return _parseMaybeAsync(bytes);
  }

  /// Listas grandes são lidas fora da UI (não trava a tela).
  Future<LoadedPlaylist> _parseMaybeAsync(List<int> bytes) =>
      bytes.length > 512 * 1024
      ? compute(_parse, bytes)
      : Future.value(_parse(bytes));
}

LoadedPlaylist _parse(List<int> bytes) {
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    text = latin1.decode(bytes);
  }
  try {
    return LoadedPlaylist(
      channels: parseM3u(text),
      epgUrl: epgUrlFromM3u(text),
    );
  } on M3uFormatException {
    throw const PlaylistLoadException(PlaylistLoader._notM3u);
  }
}
