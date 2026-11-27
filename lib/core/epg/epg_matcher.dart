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

/// channel.url → id no guia. Ordem: id exato, id sem "@…", nome normalizado.
Map<String, String> matchChannels(List<Channel> channels, XmltvData data) {
  final ids = data.channelNames.keys.toSet()..addAll(data.programmes.keys);
  final byBase = <String, String>{};
  for (final id in ids) {
    byBase.putIfAbsent(id.split('@').first.toLowerCase(), () => id);
  }
  final byName = <String, String>{};
  data.channelNames.forEach((id, names) {
    for (final n in names) {
      final k = normalizeChannelName(n);
      if (k.isNotEmpty) byName.putIfAbsent(k, () => id);
    }
  });

  final result = <String, String>{};
  for (final c in channels) {
    final tvg = c.tvgId;
    String? id;
    if (tvg != null) {
      id = ids.contains(tvg) ? tvg : byBase[tvg.split('@').first.toLowerCase()];
    }
    id ??= byName[normalizeChannelName(c.name)];
    if (id != null) result[c.url] = id;
  }
  return result;
}

/// Filtro dos programas que interessam: ids do guia que casam com algum
/// canal da lista (pelo nome do guia ou pelo tvg-id, com ou sem "@…").
bool Function(String id) wantedIds(
  List<Channel> channels,
  Map<String, List<String>> names,
) {
  final byName = matchChannels(
    channels,
    XmltvData(channelNames: names, programmes: const {}),
  ).values.toSet();
  final tvg = <String>{};
  final tvgBase = <String>{};
  for (final c in channels) {
    final t = c.tvgId;
    if (t == null) continue;
    tvg.add(t);
    tvgBase.add(t.split('@').first.toLowerCase());
  }
  return (id) =>
      byName.contains(id) ||
      tvg.contains(id) ||
      tvgBase.contains(id.split('@').first.toLowerCase());
}
