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

  /// Lê o arquivo em fluxo noutro isolate: nem o arquivo inteiro nem a
  /// lista passam por cópia (listas de 200 MB numa TV Box).
  Future<LoadedPlaylist> fromFile(String path) async {
    final f = File(path);
    if (!await f.exists()) throw const PlaylistLoadException(_fileFailed);
    final (result, error) = await compute(_parseFile, path);
    if (error != null) throw PlaylistLoadException(error);
    return result!;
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

Future<(LoadedPlaylist?, String?)> _parseFile(String path) async {
  Future<LoadedPlaylist> read(Converter<List<int>, String> decoder) async {
    final p = M3uParser();
    String? header;
    await for (final line in File(
      path,
    ).openRead().transform(decoder).transform(const LineSplitter())) {
      header ??= line;
      p.addLine(line);
    }
    return LoadedPlaylist(
      channels: p.finish(),
      epgUrl: header == null ? null : epgUrlFromM3u(header),
    );
  }

  try {
    try {
      return (await read(const Utf8Decoder()), null);
    } on FormatException {
      return (await read(const Latin1Decoder()), null);
    }
  } on M3uFormatException {
    return (null, PlaylistLoader._notM3u);
  } catch (_) {
    return (null, PlaylistLoader._fileFailed);
  }
}
