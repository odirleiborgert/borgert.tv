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
  final p = M3uParser();
  // Linha a linha sem montar a lista de todas as linhas (listas de 200 MB).
  var start = 0;
  while (start < content.length) {
    var end = content.indexOf('\n', start);
    if (end < 0) end = content.length;
    p.addLine(content.substring(start, end));
    start = end + 1;
  }
  return p.finish();
}

/// Leitor de M3U uma linha por vez (dá para ler o arquivo em fluxo).
class M3uParser {
  final channels = <Channel>[];

  // Capa, categoria e cabeçalhos se repetem em cada episódio: uma cópia só.
  final _shared = <String, String>{};
  String _one(String v) => _shared.putIfAbsent(v, () => v);

  String? _name;
  Map<String, String> _attrs = const {};
  String? _userAgent;
  String? _referrer;
  var _drm = false;
  var _first = true;

  void addLine(String raw) {
    var line = raw.trim();
    if (_first) {
      _first = false;
      if (line.startsWith('\uFEFF')) line = line.substring(1);
    }
    if (line.isEmpty) return;

    if (line.startsWith('#EXTINF')) {
      final info = _splitExtinf(line);
      _attrs = {for (final m in _attr.allMatches(info.$1)) m[1]!: m[2]!};
      _name = info.$2;
      _userAgent = null;
      _referrer = null;
      _drm = false;
    } else if (line.startsWith('#EXTVLCOPT:')) {
      final opt = line.substring('#EXTVLCOPT:'.length);
      final eq = opt.indexOf('=');
      if (eq < 0) return;
      final key = opt.substring(0, eq).toLowerCase();
      final value = _one(opt.substring(eq + 1));
      if (key == 'http-user-agent') _userAgent = value;
      if (key == 'http-referrer' || key == 'http-referer') _referrer = value;
    } else if (line.startsWith('#KODIPROP:')) {
      // Chave de DRM (ClearKey/Widevine): o mpv não decifra; o player avisa.
      final prop = line.toLowerCase();
      if (prop.contains('license_key') || prop.contains('license_type')) {
        _drm = true;
      }
    } else if (line.startsWith('#')) {
      return;
    } else if (_name != null) {
      final name = _name!;
      final group = _attrs['group-title'];
      final logo = _attrs['tvg-logo'];
      final tvgId = _attrs['tvg-id'];
      channels.add(
        Channel(
          number: channels.length + 1,
          name: name.isEmpty ? (_attrs['tvg-name'] ?? line) : name,
          url: line,
          group: (group == null || group.trim().isEmpty)
              ? kDefaultGroup
              : _one(group.trim()),
          logo: (logo == null || logo.isEmpty) ? null : _one(logo),
          tvgId: tvgId == null || tvgId.isEmpty ? null : tvgId,
          userAgent: _userAgent,
          referrer: _referrer,
          drm: _drm,
        ),
      );
      _name = null;
      _drm = false;
    }
  }

  List<Channel> finish() {
    if (channels.isEmpty) {
      throw const M3uFormatException('Nenhum canal encontrado');
    }
    return channels;
  }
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
