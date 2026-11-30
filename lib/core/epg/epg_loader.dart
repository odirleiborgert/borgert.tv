import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../channel.dart';
import 'epg_guide.dart';
import 'epg_matcher.dart';
import 'programme.dart';
import 'xmltv_parser.dart';

import 'package:xml/xml_events.dart';

class EpgLoadException implements Exception {
  const EpgLoadException(this.message);
  final String message;
  @override
  String toString() => message;
}

const _downloadFailed = 'Não consegui baixar o guia';
const _notXmltv = 'Isso não parece um guia XMLTV';

/// Baixa um XMLTV (.xml ou .xml.gz) e liga a programação aos canais.
/// O guia vai para um arquivo e é lido aos poucos: guias de centenas de MB
/// não podem ficar inteiros na memória (TV Box com 1–2 GB de RAM).
class EpgLoader {
  EpgLoader(this._client, {Future<Directory> Function()? tempDir})
    : _tempDir = tempDir ?? (() async => Directory.systemTemp);
  final http.Client _client;
  final Future<Directory> Function() _tempDir;

  /// Sem receber nada por esse tempo, desiste do download.
  static const idleTimeout = Duration(seconds: 60);

  /// [url] pode ter vários endereços separados por vírgula ou espaço: os
  /// guias são lidos um a um e juntados (o primeiro que tiver programação
  /// de um canal vence). Basta um dar certo; se todos falharem, vale o erro
  /// do primeiro.
  Future<EpgGuide> load(
    String url,
    List<Channel> channels,
    DateTime now,
  ) async {
    final urls = splitEpgUrls(url);
    if (urls.isEmpty) throw const EpgLoadException(_downloadFailed);
    final byChannel = <String, List<Programme>>{};
    EpgLoadException? firstError;
    var ok = 0;
    for (final u in urls) {
      // Canais já com programação não precisam do próximo guia.
      final missing = [
        for (final c in channels)
          if (!byChannel.containsKey(c.url)) c,
      ];
      if (missing.isEmpty) break;
      try {
        final got = await _loadOne(u, missing, now);
        ok++;
        got.forEach((k, v) => byChannel.putIfAbsent(k, () => v));
      } on EpgLoadException catch (e) {
        firstError ??= e;
      }
    }
    if (ok == 0) throw firstError ?? const EpgLoadException(_downloadFailed);
    return EpgGuide(
      sourceUrl: url.trim(),
      fetchedAt: now,
      byChannel: byChannel,
    );
  }

  Future<Map<String, List<Programme>>> _loadOne(
    String url,
    List<Channel> channels,
    DateTime now,
  ) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      throw const EpgLoadException(_downloadFailed);
    }
    final dir = await _tempDir();
    final file = File(
      '${dir.path}${Platform.pathSeparator}'
      'epg_${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      try {
        final res = await _client
            .send(http.Request('GET', uri))
            .timeout(idleTimeout);
        if (res.statusCode != 200) {
          throw const EpgLoadException(_downloadFailed);
        }
        await res.stream.timeout(idleTimeout).pipe(file.openWrite());
      } on EpgLoadException {
        rethrow;
      } catch (_) {
        throw const EpgLoadException(_downloadFailed);
      }

      final byChannel = await compute(
        _parseAndMatch,
        _Job(file.path, channels, now),
      );
      if (byChannel == null) throw const EpgLoadException(_notXmltv);
      return byChannel;
    } finally {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }
}

/// Endereços do campo do guia (separados por vírgula, ponto e vírgula ou
/// espaço).
List<String> splitEpgUrls(String text) => [
  for (final u in text.split(RegExp(r'[\s,;]+')))
    if (u.isNotEmpty) u,
];

class _Job {
  const _Job(this.path, this.channels, this.now);
  final String path;
  final List<Channel> channels;
  final DateTime now;
}

final _declaredLatin1 = RegExp(
  r'encoding="(iso-8859-1|latin-?1|windows-1252)"',
  caseSensitive: false,
);

/// Bytes do guia, já descompactados se vier em .gz.
Future<Stream<List<int>>> _bytes(File f) async {
  final raf = await f.open();
  final magic = await raf.read(2);
  await raf.close();
  final gz = magic.length == 2 && magic[0] == 0x1f && magic[1] == 0x8b;
  final raw = f.openRead();
  return gz ? raw.transform(gzip.decoder) : raw;
}

/// Primeiros [n] bytes (para descobrir a codificação).
Future<List<int>> _head(Stream<List<int>> s, int n) async {
  final out = <int>[];
  await for (final chunk in s) {
    out.addAll(chunk);
    if (out.length >= n) break;
  }
  return out;
}

/// UTF-8, ou Latin-1 se o XML declarar ou se o começo não for UTF-8 válido.
Converter<List<int>, String> _decoderFor(List<int> head) {
  final decl = latin1.decode(head.take(200).toList());
  if (_declaredLatin1.hasMatch(decl)) return latin1.decoder;
  // O pedaço pode cortar um caractere de vários bytes no fim.
  for (var cut = 0; cut <= 3 && cut <= head.length; cut++) {
    try {
      utf8.decode(head.sublist(0, head.length - cut));
      return const Utf8Decoder(allowMalformed: true);
    } on FormatException {
      continue;
    }
  }
  return latin1.decoder;
}

/// Roda fora da UI. null = não é um XMLTV válido.
Future<Map<String, List<Programme>>?> _parseAndMatch(_Job job) async {
  try {
    final f = File(job.path);
    final head = await _head(await _bytes(f), 64 * 1024);
    final decoder = _decoderFor(head);
    final reader = XmltvReader(
      from: job.now.subtract(const Duration(hours: 2)),
      to: job.now.add(const Duration(hours: 48)),
      select: (names) => wantedIds(job.channels, names),
    );
    final text = (await _bytes(f)).transform(decoder);
    await for (final events in text.toXmlEvents()) {
      events.forEach(reader.add);
    }
    final data = reader.finish();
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
