import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../channel.dart';
import 'epg_guide.dart';
import 'epg_matcher.dart';
import 'programme.dart';
import 'xmltv_parser.dart';

class EpgLoadException implements Exception {
  const EpgLoadException(this.message);
  final String message;
  @override
  String toString() => message;
}

const _downloadFailed = 'Não consegui baixar o guia';
const _notXmltv = 'Isso não parece um guia XMLTV';

/// Baixa um XMLTV (.xml ou .xml.gz) e liga a programação aos canais.
class EpgLoader {
  EpgLoader(this._client);
  final http.Client _client;

  Future<EpgGuide> load(
    String url,
    List<Channel> channels,
    DateTime now,
  ) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      throw const EpgLoadException(_downloadFailed);
    }
    final http.Response res;
    try {
      res = await _client.get(uri).timeout(const Duration(seconds: 90));
    } catch (_) {
      throw const EpgLoadException(_downloadFailed);
    }
    if (res.statusCode != 200) throw const EpgLoadException(_downloadFailed);

    final byChannel = await compute(
      _parseAndMatch,
      _Job(res.bodyBytes, channels, now),
    );
    if (byChannel == null) throw const EpgLoadException(_notXmltv);
    return EpgGuide(
      sourceUrl: url.trim(),
      fetchedAt: now,
      byChannel: byChannel,
    );
  }
}

class _Job {
  const _Job(this.bytes, this.channels, this.now);
  final Uint8List bytes;
  final List<Channel> channels;
  final DateTime now;
}

final _declaredLatin1 = RegExp(
  r'encoding="(iso-8859-1|latin-?1|windows-1252)"',
  caseSensitive: false,
);

/// UTF-8, ou Latin-1 se o XML declarar ou se o UTF-8 for inválido.
String _decode(List<int> bytes) {
  final head = latin1.decode(bytes.take(200).toList());
  if (_declaredLatin1.hasMatch(head)) return latin1.decode(bytes);
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

/// Roda fora da UI. null = não é um XMLTV válido.
Map<String, List<Programme>>? _parseAndMatch(_Job job) {
  try {
    var bytes = job.bytes as List<int>;
    if (bytes.length > 1 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
      bytes = gzip.decode(bytes);
    }
    final text = _decode(bytes);
    final data = parseXmltv(
      text,
      from: job.now.subtract(const Duration(hours: 2)),
      to: job.now.add(const Duration(hours: 48)),
    );
    if (data.channelNames.isEmpty && data.programmes.isEmpty) return null;
    final matches = matchChannels(job.channels, data);
    return {
      for (final e in matches.entries)
        if ((data.programmes[e.value] ?? const []).isNotEmpty)
          e.key: data.programmes[e.value]!,
    };
  } catch (_) {
    return null;
  }
}
