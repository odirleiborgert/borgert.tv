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

/// Marcadores na forma de exibir; a posição é o código gravado.
const _tagValues = [
  'Dublado',
  'Legendado',
  'Dual',
  'Nacional',
  '4K',
  'UHD',
  'FHD',
  'HD',
  'SD',
  '2160p',
  '1080p',
  '720p',
  '480p',
  'H265',
  'HEVC',
];

/// [parseTitle] já feito, compacto para gravar junto da lista e não
/// refazer a cada abertura: `[nome, ano, marcadores, temporada, episódio]`.
/// Nome = tamanho do começo de [raw] quando ele é o começo do nome cru;
/// ano 0 = sem ano; marcadores = uma letra por marcador ('a' + código).
/// O que sobra no fim é cortado quando vazio (sem episódio, sem marcador…).
List<Object> encodeTitle(String raw, ParsedTitle t) {
  final tags = String.fromCharCodes([
    for (final x in t.tags) 0x61 + _tagValues.indexOf(x),
  ]);
  return [
    raw.startsWith(t.name) ? t.name.length : t.name,
    if (t.year != null || tags.isNotEmpty || t.isEpisode) t.year ?? 0,
    if (tags.isNotEmpty || t.isEpisode) tags,
    if (t.isEpisode) ...[t.season!, t.episode!],
  ];
}

/// Volta de [encodeTitle]; null se [e] não for desse formato.
ParsedTitle? decodeTitle(String raw, Object? e) {
  if (e is! List || e.isEmpty) return null;
  final n = e[0];
  final String name;
  if (n is int) {
    if (n < 0 || n > raw.length) return null;
    name = raw.substring(0, n);
  } else if (n is String) {
    name = n;
  } else {
    return null;
  }
  final year = e.length > 1 ? e[1] as int : 0;
  final tags = e.length > 2 ? e[2] as String : '';
  return ParsedTitle(
    name: name,
    year: year == 0 ? null : year,
    season: e.length > 4 ? e[3] as int : null,
    episode: e.length > 4 ? e[4] as int : null,
    tags: [for (final u in tags.codeUnits) _tagValues[u - 0x61]],
  );
}

/// "Ação Total!" → "acao total".
/// Uma passada só: roda 800 mil vezes ao montar uma lista grande.
String normalizeKey(String s) {
  final lower = s.toLowerCase();
  final out = StringBuffer();
  var gap = false; // separador pendente entre palavras
  for (var i = 0; i < lower.length; i++) {
    var u = lower.codeUnitAt(i);
    if (u >= 0x80) {
      final a = _accents[lower[i]];
      if (a != null) u = a.codeUnitAt(0);
    }
    if ((u >= 0x61 && u <= 0x7a) || (u >= 0x30 && u <= 0x39)) {
      if (gap && out.isNotEmpty) out.writeCharCode(0x20);
      gap = false;
      out.writeCharCode(u);
    } else {
      gap = true;
    }
  }
  return out.toString();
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
final _episodeRe = RegExp(
  r'(?:^|[\s._\-\[(|])(?:[st](\d{1,2})[\s._]*e(\d{1,3})|(\d{1,2})x(\d{2,3}))(?=$|[\s._\-\])|])',
  caseSensitive: false,
);
final _parenYearRe = RegExp(r'\((19\d{2}|20\d{2})\)');
final _looseYearRe = RegExp(r'(?<![0-9])(19\d{2}|20\d{2})(?![0-9])');
// Parêntese grudado numa palavra é parte do nome ("(Des)encontro",
// "Amigo(s)"); solto, é anotação ("(Legendado)") e sai.
final _bracketRe = RegExp(
  r'\[[^\]]*\]|(?<![\p{L}\p{N}])\([^)]*\)(?![\p{L}\p{N}])',
  unicode: true,
);

/// Muda quando [parseTitle] passa a ler nomes de outro jeito: os títulos
/// gravados com a lista por uma versão anterior são lidos de novo.
const kTitleParserVersion = 2;

ParsedTitle parseTitle(String raw) {
  var s = raw.trim();

  // Versões, na ordem em que aparecem.
  final tags = <String>[];
  _forEachTag(s, (start, end, t) {
    if (!tags.contains(t)) tags.add(t);
  });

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

  s = s.replaceAll(_bracketRe, ' ');
  s = _removeTags(s);
  // "Friends.S02" → nomes com pontos no lugar de espaços.
  if (!s.trim().contains(' ') && s.contains('.')) s = s.replaceAll('.', ' ');
  s = _trimEdges(_collapseSpaces(s.replaceAll('_', ' ')));

  return ParsedTitle(
    name: s.isEmpty ? raw.trim() : s,
    year: year,
    season: season,
    episode: episode,
    tags: tags,
  );
}

// Varreduras à mão no lugar de regex: com 800 mil nomes, cada regex
// custava ~1 s no PC e ~15 s na TV Box.

bool _isAlnum(int u) =>
    (u >= 0x30 && u <= 0x39) ||
    (u >= 0x41 && u <= 0x5a) ||
    (u >= 0x61 && u <= 0x7a);

/// Cada palavra (letras/dígitos ASCII) que é um marcador de [_tagMap].
void _forEachTag(String s, void Function(int start, int end, String t) f) {
  var i = 0;
  while (i < s.length) {
    if (!_isAlnum(s.codeUnitAt(i))) {
      i++;
      continue;
    }
    final start = i;
    while (i < s.length && _isAlnum(s.codeUnitAt(i))) {
      i++;
    }
    if (i - start <= 9) {
      final t = _tagMap[s.substring(start, i).toLowerCase()];
      if (t != null) f(start, i, t);
    }
  }
}

String _removeTags(String s) {
  StringBuffer? out;
  var last = 0;
  _forEachTag(s, (start, end, _) {
    (out ??= StringBuffer())
      ..write(s.substring(last, start))
      ..write(' ');
    last = end;
  });
  if (out == null) return s;
  return (out!..write(s.substring(last))).toString();
}

/// Os mesmos espaços que o `\s` do Dart.
bool _isSpace(int u) =>
    u == 0x20 ||
    (u >= 0x09 && u <= 0x0d) ||
    u == 0xa0 ||
    u == 0x1680 ||
    (u >= 0x2000 && u <= 0x200a) ||
    u == 0x2028 ||
    u == 0x2029 ||
    u == 0x202f ||
    u == 0x205f ||
    u == 0x3000 ||
    u == 0xfeff;

/// Cada sequência de espaços vira um espaço só.
String _collapseSpaces(String s) {
  final out = StringBuffer();
  var i = 0;
  var changed = false;
  while (i < s.length) {
    final u = s.codeUnitAt(i);
    if (!_isSpace(u)) {
      out.writeCharCode(u);
      i++;
      continue;
    }
    var j = i + 1;
    while (j < s.length && _isSpace(s.codeUnitAt(j))) {
      j++;
    }
    if (j - i > 1 || u != 0x20) changed = true;
    out.writeCharCode(0x20);
    i = j;
  }
  return changed ? out.toString() : s;
}

bool _isEdge(int u) =>
    _isSpace(u) ||
    u == 0x7c || // |
    u == 0x2d || // -
    u == 0x5f || // _
    u == 0x2e || // .
    u == 0x3a; // :

/// Tira espaços e | - _ . : das pontas.
String _trimEdges(String s) {
  var a = 0, b = s.length;
  while (a < b && _isEdge(s.codeUnitAt(a))) {
    a++;
  }
  while (b > a && _isEdge(s.codeUnitAt(b - 1))) {
    b--;
  }
  return a == 0 && b == s.length ? s : s.substring(a, b);
}
