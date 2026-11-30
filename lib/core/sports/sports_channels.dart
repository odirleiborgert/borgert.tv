import '../channel.dart';
import '../epg/epg_matcher.dart';

/// Nomes da agenda que não batem sozinhos com os da lista (já normalizados)
/// → nomes a tentar, em ordem.
const _aliases = {
  'premiere': ['premiereclubes', 'premiere'],
  'amazonprime': ['amazonprimevideo', 'primevideo'],
  'primevideo': ['amazonprimevideo', 'primevideo'],
  'bandsport': ['bandsports'],
  'tntsports': ['tntsports', 'tnt'],
  'recordtv': ['record'],
  'getv': ['getv', 'ge'],
};

final _trailingDigits = RegExp(r'^\d+$');

/// Liga os nomes de canal da agenda ("SporTV 2", "CazéTV", "sportv-2") aos
/// canais da lista. Ordem: nome igual (sem acento, espaço e símbolo), apelido
/// conhecido, nome tolerante ("Record TV" → "Record") e, por fim, o primeiro
/// canal numerado ("Disney+" → "Disney+ 01").
class SportsChannelMatcher {
  SportsChannelMatcher(List<Channel> channels) {
    for (final c in channels) {
      if (c.drm) continue;
      _exact.putIfAbsent(normalizeChannelName(c.name), () => c);
      final loose = looseChannelName(c.name);
      if (loose.isNotEmpty) _loose.putIfAbsent(loose, () => c);
      _all.add(c);
    }
  }

  final _exact = <String, Channel>{};
  final _loose = <String, Channel>{};
  final _all = <Channel>[];
  final _cache = <String, Channel?>{};

  Channel? match(String name) => _cache.putIfAbsent(name, () => _find(name));

  Channel? _find(String name) {
    final n = normalizeChannelName(name.replaceAll(RegExp('[-_]'), ' '));
    // Transmissões no YouTube ("Youtube ESPN Brasil") não são canais da lista.
    if (n.isEmpty || n.startsWith('youtube')) return null;
    final tries = [n, ...?_aliases[n]];
    for (final t in tries) {
      if (_exact[t] case final c?) return c;
    }
    final loose = looseChannelName(name.replaceAll(RegExp('[-_]'), ' '));
    if (loose.isNotEmpty) {
      if (_loose[loose] case final c?) return c;
    }
    for (final t in tries) {
      if (_numbered(t) case final c?) return c;
    }
    return null;
  }

  /// "disney" → o canal "Disney+ 01" (o de menor número).
  Channel? _numbered(String base) {
    Channel? best;
    int? bestN;
    for (final c in _all) {
      final n = normalizeChannelName(c.name);
      if (!n.startsWith(base) || n.length == base.length) continue;
      final rest = n.substring(base.length);
      if (!_trailingDigits.hasMatch(rest)) continue;
      final v = int.parse(rest);
      if (bestN == null || v < bestN) {
        best = c;
        bestN = v;
      }
    }
    return best;
  }

  /// Canais da lista para estes nomes, sem repetir.
  List<Channel> matchAll(Iterable<String> names) {
    final out = <Channel>[];
    for (final name in names) {
      final c = match(name);
      if (c != null && !out.contains(c)) out.add(c);
    }
    return out;
  }
}
