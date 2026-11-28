import 'channel.dart';

const kDefaultGroup = 'Outros';

class M3uFormatException implements Exception {
  const M3uFormatException(this.message);
  final String message;
  @override
  String toString() => 'M3uFormatException: $message';
}

final _attr = RegExp(r'([\w-]+)="([^"]*)"');

/// Endereço do guia (url-tvg ou x-tvg-url) do cabeçalho #EXTM3U, ou null.
String? epgUrlFromM3u(String content) {
  if (content.startsWith('\uFEFF')) content = content.substring(1);
  final nl = content.indexOf('\n');
  final first = (nl < 0 ? content : content.substring(0, nl)).trim();
  if (!first.startsWith('#EXTM3U')) return null;
  final attrs = {
    for (final m in _attr.allMatches(first)) m[1]!.toLowerCase(): m[2]!,
  };
  final raw = attrs['url-tvg'] ?? attrs['x-tvg-url'];
  if (raw == null) return null;
  final url = raw.split(',').first.trim();
  return url.isEmpty ? null : url;
}

/// Lê o conteúdo de uma lista M3U. Lança [M3uFormatException] se não houver
/// nenhum canal (#EXTINF seguido de URL).
List<Channel> parseM3u(String content) {
  if (content.startsWith('﻿')) content = content.substring(1);
  final channels = <Channel>[];

  String? name;
  Map<String, String> attrs = const {};
  String? userAgent;
  String? referrer;
  var drm = false;

  // Capa e categoria se repetem em cada episódio: uma cópia só na memória.
  final shared = <String, String>{};
  String one(String v) => shared.putIfAbsent(v, () => v);

  // Linha a linha sem montar a lista de todas as linhas (listas de 200 MB).
  var start = 0;
  while (start < content.length) {
    var end = content.indexOf('\n', start);
    if (end < 0) end = content.length;
    final line = content.substring(start, end).trim();
    start = end + 1;
    if (line.isEmpty) continue;

    if (line.startsWith('#EXTINF')) {
      final info = _splitExtinf(line);
      attrs = {for (final m in _attr.allMatches(info.$1)) m[1]!: m[2]!};
      name = info.$2;
      userAgent = null;
      referrer = null;
      drm = false;
    } else if (line.startsWith('#EXTVLCOPT:')) {
      final opt = line.substring('#EXTVLCOPT:'.length);
      final eq = opt.indexOf('=');
      if (eq < 0) continue;
      final key = opt.substring(0, eq).toLowerCase();
      final value = opt.substring(eq + 1);
      if (key == 'http-user-agent') userAgent = value;
      if (key == 'http-referrer' || key == 'http-referer') referrer = value;
    } else if (line.startsWith('#KODIPROP:')) {
      // Chave de DRM (ClearKey/Widevine): o mpv não decifra; o player avisa.
      final prop = line.toLowerCase();
      if (prop.contains('license_key') || prop.contains('license_type')) {
        drm = true;
      }
    } else if (line.startsWith('#')) {
      continue;
    } else if (name != null) {
      final group = attrs['group-title'];
      final logo = attrs['tvg-logo'];
      channels.add(
        Channel(
          number: channels.length + 1,
          name: name.isEmpty ? (attrs['tvg-name'] ?? line) : name,
          url: line,
          group: (group == null || group.trim().isEmpty)
              ? kDefaultGroup
              : one(group.trim()),
          logo: (logo == null || logo.isEmpty) ? null : one(logo),
          tvgId: attrs['tvg-id']?.isEmpty ?? true ? null : attrs['tvg-id'],
          userAgent: userAgent,
          referrer: referrer,
          drm: drm,
        ),
      );
      name = null;
      drm = false;
    }
  }

  if (channels.isEmpty) {
    throw const M3uFormatException('Nenhum canal encontrado');
  }
  return channels;
}

/// Separa "#EXTINF:-1 attrs...,Nome" em (atributos, nome), usando a primeira
/// vírgula fora de aspas (o nome pode conter vírgulas).
(String, String) _splitExtinf(String line) {
  var inQuotes = false;
  var cut = -1;
  for (var i = 0; i < line.length; i++) {
    final c = line.codeUnitAt(i);
    if (c == 0x22) {
      inQuotes = !inQuotes;
    } else if (c == 0x2C && !inQuotes) {
      cut = i;
      break;
    }
  }
  if (cut < 0) return (line, '');
  return (line.substring(0, cut), line.substring(cut + 1).trim());
}
