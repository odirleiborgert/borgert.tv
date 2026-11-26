/// Lê o nome de um item de lista de filmes/séries:
/// "Breaking Bad S01 E03 [Dublado] 4K" → nome, temporada, episódio, versões.
class ParsedTitle {
  const ParsedTitle({
    required this.name,
    this.year,
    this.season,
    this.episode,
    this.tags = const [],
  });

  /// Nome limpo, para exibir e buscar no TMDB.
  final String name;
  final int? year;
  final int? season;
  final int? episode;

  /// Marcadores de versão na ordem em que aparecem (Dublado, Legendado, 4K…).
  final List<String> tags;

  bool get isEpisode => season != null && episode != null;

  /// Chave estável: sem acentos/caixa, + ano quando houver.
  String get key =>
      year == null ? normalizeKey(name) : '${normalizeKey(name)}|$year';
}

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

/// "Ação Total!" → "acao total".
String normalizeKey(String s) {
  final lower = s.toLowerCase().split('').map((c) => _accents[c] ?? c).join();
  return lower.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

/// Rótulo da versão: "Dublado · 4K"; sem marcadores, "Original".
String versionLabel(List<String> tags) =>
    tags.isEmpty ? 'Original' : tags.join(' · ');

// Marcadores reconhecidos → como exibir.
const _tagMap = {
  'dublado': 'Dublado',
  'dub': 'Dublado',
  'legendado': 'Legendado',
  'leg': 'Legendado',
  'dual': 'Dual',
  'nacional': 'Nacional',
  '4k': '4K',
  'uhd': 'UHD',
  'fhd': 'FHD',
  'hd': 'HD',
  'sd': 'SD',
  '2160p': '2160p',
  '1080p': '1080p',
  '720p': '720p',
  '480p': '480p',
  'h265': 'H265',
  'hevc': 'HEVC',
};
final _tagRe = RegExp(
  r'(?<![a-z0-9])(' + _tagMap.keys.join('|') + r')(?![a-z0-9])',
  caseSensitive: false,
);
final _episodeRe = RegExp(
  r'(?:^|[\s._\-\[(|])(?:[st](\d{1,2})[\s._]*e(\d{1,3})|(\d{1,2})x(\d{2,3}))(?=$|[\s._\-\])|])',
  caseSensitive: false,
);
final _parenYearRe = RegExp(r'\((19\d{2}|20\d{2})\)');
final _looseYearRe = RegExp(r'(?<![0-9])(19\d{2}|20\d{2})(?![0-9])');

ParsedTitle parseTitle(String raw) {
  var s = raw.trim();

  // Versões, na ordem em que aparecem.
  final tags = <String>[];
  for (final m in _tagRe.allMatches(s)) {
    final t = _tagMap[m[1]!.toLowerCase()]!;
    if (!tags.contains(t)) tags.add(t);
  }

  // Episódio: o nome da série é o que vem antes do código.
  int? season, episode;
  final ep = _episodeRe.firstMatch(s);
  if (ep != null) {
    season = int.parse(ep[1] ?? ep[3]!);
    episode = int.parse(ep[2] ?? ep[4]!);
    s = s.substring(0, ep.start);
  }

  // Ano: "(2010)" vale mais; senão um ano solto que não seja o começo do nome.
  int? year;
  final py = _parenYearRe.firstMatch(s);
  if (py != null) {
    year = int.parse(py[1]!);
    s = s.replaceRange(py.start, py.end, ' ');
  } else {
    final loose = _looseYearRe
        .allMatches(s)
        .where((m) => s.substring(0, m.start).trim().isNotEmpty);
    if (loose.isNotEmpty) {
      final m = loose.last;
      year = int.parse(m[1]!);
      s = s.replaceRange(m.start, m.end, ' ');
    }
  }

  s = s.replaceAll(RegExp(r'\[[^\]]*\]|\([^)]*\)'), ' ');
  s = s.replaceAll(_tagRe, ' ');
  // "Friends.S02" → nomes com pontos no lugar de espaços.
  if (!s.trim().contains(' ') && s.contains('.')) s = s.replaceAll('.', ' ');
  s = s.replaceAll('_', ' ');
  s = s.replaceAll(RegExp(r'\s+'), ' ');
  s = s.replaceAll(RegExp(r'^[\s|\-_.:]+|[\s|\-_.:]+$'), '');

  return ParsedTitle(
    name: s.isEmpty ? raw.trim() : s,
    year: year,
    season: season,
    episode: episode,
    tags: tags,
  );
}
