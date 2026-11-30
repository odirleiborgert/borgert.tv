import '../channel.dart';
import 'xmltv_parser.dart';

const _accents = {
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ç': 'c',
  'ñ': 'n',
};
final _parens = RegExp(r'\([^)]*\)|\[[^\]]*\]');
// Só códigos de país/região: "HBO - Family" não pode virar "family".
final _prefix = RegExp(
  r'^(br|pt|us|uk|es|ar|mx|fr|it|de|ca|cl|co|pe|uy|py|latam|lat)\s*[-:|]\s*',
);
final _quality = RegExp(r'\b(hd|sd|fhd|uhd|4k|h265)\b');
final _nonAlnum = RegExp(r'[^a-z0-9]');

/// Nome comparável: "BR - Band HD" → "band".
String normalizeChannelName(String name) {
  var s = name.toLowerCase();
  s = s.split('').map((c) => _accents[c] ?? c).join();
  s = s.replaceAll(_parens, ' ').trim();
  s = s.replaceFirst(_prefix, '');
  s = s.replaceAll(_quality, ' ');
  return s.replaceAll(_nonAlnum, '');
}

// "São Paulo/SP  Globo" (guias que prefixam a cidade).
final _cityPrefix = RegExp(r'^[a-z .]+/[a-z]{2}\s+');
// Siglas de estado no fim do nome do canal: "Globo SP" → "Globo".
final _ufSuffix = RegExp(
  r'\s(ac|al|ap|am|ba|ce|df|es|go|ma|mt|ms|mg|pa|pb|pr|pe|pi|rj|rn|rs|ro|rr|'
  r'sc|sp|se|to)$',
);
final _filler = RegExp(r'\b(channel|canal|tv|the|brasil|brazil)\b');

/// Nome comparável, mais tolerante (segunda tentativa): sem cidade no
/// começo, sem "³", sem estado no fim e sem palavras como "Channel", "TV"
/// e "Brasil". "São Paulo/SP  The History Channel HD ³" → "history".
/// Vazio se não sobrar nada ("TV Brasil").
String looseChannelName(String name) {
  var s = name.toLowerCase();
  s = s.split('').map((c) => _accents[c] ?? c).join();
  s = s.replaceAll(RegExp('[²³¹]'), ' ');
  s = s.replaceAll(_parens, ' ').trim();
  s = s.replaceFirst(_cityPrefix, '');
  s = s.replaceFirst(_prefix, '');
  s = s.replaceAll(_quality, ' ').trim();
  if (s.contains(' ')) s = s.replaceFirst(_ufSuffix, '');
  s = s.replaceAll(_filler, ' ');
  return s.replaceAll(_nonAlnum, '');
}

/// channel.url → id no guia. Ordem: id exato, id sem "@…", nome
/// normalizado e, por fim, o nome tolerante ([looseChannelName]).
Map<String, String> matchChannels(List<Channel> channels, XmltvData data) {
  final ids = data.channelNames.keys.toSet()..addAll(data.programmes.keys);
  final byBase = <String, String>{};
  for (final id in ids) {
    byBase.putIfAbsent(id.split('@').first.toLowerCase(), () => id);
  }
  final byName = <String, String>{};
  final byLoose = <String, String>{};
  // Prefere ids com programação (guias listam canais vazios também).
  final withProgrammes = [
    ...data.channelNames.keys.where(
      (id) => (data.programmes[id] ?? const []).isNotEmpty,
    ),
    ...data.channelNames.keys.where(
      (id) => (data.programmes[id] ?? const []).isEmpty,
    ),
  ];
  for (final id in withProgrammes) {
    for (final n in data.channelNames[id]!) {
      final k = normalizeChannelName(n);
      if (k.isNotEmpty) byName.putIfAbsent(k, () => id);
      final l = looseChannelName(n);
      if (l.isNotEmpty) byLoose.putIfAbsent(l, () => id);
    }
  }

  final result = <String, String>{};
  for (final c in channels) {
    final tvg = c.tvgId;
    String? id;
    if (tvg != null) {
      id = ids.contains(tvg) ? tvg : byBase[tvg.split('@').first.toLowerCase()];
    }
    id ??= byName[normalizeChannelName(c.name)];
    if (id == null) {
      final l = looseChannelName(c.name);
      if (l.isNotEmpty) id = byLoose[l];
    }
    if (id != null) result[c.url] = id;
  }
  return result;
}

/// Filtro dos programas que interessam: ids do guia que casam com algum
/// canal da lista (pelo nome, normal ou tolerante, ou pelo tvg-id, com ou
/// sem "@…"). Guarda todos os candidatos: o guia pode ter vários "Globo"
/// (um por cidade) e só depois se sabe qual tem programação.
bool Function(String id) wantedIds(
  List<Channel> channels,
  Map<String, List<String>> names,
) {
  final keys = <String>{};
  final loose = <String>{};
  final tvg = <String>{};
  final tvgBase = <String>{};
  for (final c in channels) {
    keys.add(normalizeChannelName(c.name));
    final l = looseChannelName(c.name);
    if (l.isNotEmpty) loose.add(l);
    final t = c.tvgId;
    if (t == null) continue;
    tvg.add(t);
    tvgBase.add(t.split('@').first.toLowerCase());
  }
  keys.remove('');
  final byName = <String>{
    for (final MapEntry(key: id, value: ns) in names.entries)
      if (ns.any(
        (n) =>
            keys.contains(normalizeChannelName(n)) ||
            loose.contains(looseChannelName(n)),
      ))
        id,
  };
  return (id) =>
      byName.contains(id) ||
      tvg.contains(id) ||
      tvgBase.contains(id.split('@').first.toLowerCase());
}
