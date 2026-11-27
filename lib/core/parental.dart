import 'dart:convert';

import 'channel.dart';
import 'vod/title_parser.dart';
import 'vod/vod_catalog.dart';

/// O que o perfil em uso pode ver agora.
enum ContentRule {
  /// Tudo (bloqueio desligado ou liberado com a senha).
  all,

  /// Sem categorias adultas.
  noAdult,

  /// Perfil infantil: só conteúdo infantil.
  kidsOnly,
}

const _adultWords = {
  'adulto',
  'adultos',
  'adulta',
  'adultas',
  'adult',
  'adults',
  'xxx',
  'hot',
  'sexy',
  'sexo',
  'erotico',
  'eroticos',
  'erotica',
  'eroticas',
  'porn',
  'porno',
  'playboy',
};

const _kidsWords = {
  'infantil',
  'infantis',
  'kids',
  'kid',
  'crianca',
  'criancas',
  'desenho',
  'desenhos',
  'animacao',
  'animacoes',
  'cartoon',
  'cartoons',
};

/// Nomes de canais infantis conhecidos (palavras inteiras).
const _kidsChannels = [
  'discovery kids',
  'gloob',
  'gloobinho',
  'cartoon',
  'nick',
  'nickelodeon',
  'disney',
  'boomerang',
  'baby',
  'tooncast',
  'zoomoo',
];

Set<String> _words(String s) =>
    normalizeKey(s).split(' ').where((w) => w.isNotEmpty).toSet();

/// Categoria de conteúdo adulto (pelo nome do grupo).
bool isAdultGroup(String group) {
  final lower = group.toLowerCase();
  if (RegExp(r'(?<![0-9])(\+18|18\+)').hasMatch(lower)) return true;
  return _words(group).any(_adultWords.contains);
}

/// Categoria infantil (pelo nome do grupo).
bool isKidsGroup(String group) => _words(group).any(_kidsWords.contains);

/// Canal infantil: grupo infantil ou nome de canal infantil conhecido.
bool isKidsChannel(Channel c) =>
    isKidsGroup(c.group) || _isKidsChannelName(c.name);

List<Channel> filterChannels(List<Channel> all, ContentRule rule) {
  if (rule == ContentRule.all) return all;
  // Grupos são poucos (centenas): decide uma vez por grupo.
  final adult = <String, bool>{};
  final kids = <String, bool>{};
  return [
    for (final c in all)
      if (!adult.putIfAbsent(c.group, () => isAdultGroup(c.group)) &&
          (rule == ContentRule.noAdult ||
              kids.putIfAbsent(c.group, () => isKidsGroup(c.group)) ||
              _isKidsChannelName(c.name)))
        c,
  ];
}

final _kidsChannelRe = RegExp(
  '(?<![a-z0-9])(${_kidsChannels.join('|')})(?![a-z0-9])',
);

bool _isKidsChannelName(String name) =>
    _kidsChannelRe.hasMatch(name.toLowerCase());

/// Decide uma vez por grupo se a regra permite.
bool Function(String) _groupFilter(ContentRule rule) {
  final memo = <String, bool>{};
  return (g) => memo.putIfAbsent(
    g,
    () => switch (rule) {
      ContentRule.all => true,
      ContentRule.noAdult => !isAdultGroup(g),
      ContentRule.kidsOnly => !isAdultGroup(g) && isKidsGroup(g),
    },
  );
}

/// Catálogo só com o que a regra permite (o mesmo objeto se [ContentRule.all]).
VodCatalog filterCatalog(VodCatalog c, ContentRule rule) {
  if (rule == ContentRule.all) return c;
  final allows = _groupFilter(rule);
  final movies = [
    for (final m in c.movies)
      if (allows(m.group)) m,
  ];
  final series = [
    for (final s in c.series)
      if (allows(s.group)) s,
  ];
  // Nada saiu: mesmo objeto (quem depende dele não recalcula à toa).
  if (movies.length == c.movies.length && series.length == c.series.length) {
    return c;
  }
  return VodCatalog(movies: movies, series: series);
}

/// Exatamente 4 dígitos.
bool isValidPin(String s) => RegExp(r'^\d{4}$').hasMatch(s);

/// Embaralha a senha (FNV-1a repetido com sal fixo). Não é criptografia:
/// só evita deixar os 4 dígitos legíveis no arquivo.
String hashPin(String pin) {
  var h = 0x811c9dc5;
  final bytes = utf8.encode('bbox-parental:$pin');
  for (var round = 0; round < 1000; round++) {
    for (final b in bytes) {
      h ^= b;
      h = (h * 0x01000193) & 0xffffffff;
    }
    h ^= round;
  }
  return h.toRadixString(16).padLeft(8, '0');
}

/// Controle parental da casa: ligado quando há senha.
class ParentalSettings {
  const ParentalSettings({this.pinHash});
  final String? pinHash;

  static const off = ParentalSettings();

  bool get enabled => pinHash != null;

  ParentalSettings withPin(String pin) =>
      ParentalSettings(pinHash: hashPin(pin));

  bool check(String pin) => pinHash != null && hashPin(pin) == pinHash;

  Map<String, dynamic> toJson() => {'pinHash': ?pinHash};

  factory ParentalSettings.fromJson(Map<String, dynamic> j) =>
      ParentalSettings(pinHash: j['pinHash'] as String?);
}
