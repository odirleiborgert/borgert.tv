import 'channel.dart';
import 'vod/title_parser.dart';

/// Identidade do canal para favoritos/recentes: nome limpo (sobrevive a
/// trocar a URL da lista); sem nome, a própria URL.
String channelKey(Channel c) {
  final k = normalizeKey(c.name);
  return k.isEmpty ? c.url : k;
}

/// Últimos canais assistidos, mais recente primeiro.
class RecentChannels {
  const RecentChannels(this.keys);
  static const empty = RecentChannels([]);
  static const max = 20;

  final List<String> keys;

  RecentChannels touch(String key) =>
      RecentChannels([key, ...keys.where((k) => k != key)].take(max).toList());

  List<String> toJson() => keys;

  factory RecentChannels.fromJson(Object? j) =>
      RecentChannels([for (final k in j as List? ?? const []) k as String]);
}

/// Busca por parte do nome (sem acento) ou pelo começo do número.
List<Channel> searchChannels(List<Channel> all, String q) {
  final t = q.trim();
  if (t.isEmpty) return const [];
  final isNumber = int.tryParse(t) != null;
  final k = normalizeKey(t);
  return [
    for (final c in all)
      if ((isNumber && '${c.number}'.startsWith(t)) ||
          (k.isNotEmpty && normalizeKey(c.name).contains(k)))
        c,
  ];
}

/// Canais na ordem das chaves; chaves sem canal na lista atual ficam de
/// fora. Canais com o mesmo nome (ex.: Globo SP e RJ) aparecem todos, na
/// ordem da lista — assim nunca toca um diferente do escolhido.
List<Channel> channelsForKeys(List<Channel> all, List<String> keys) {
  final byKey = <String, List<Channel>>{};
  for (final c in all) {
    (byKey[channelKey(c)] ??= []).add(c);
  }
  return [for (final k in keys) ...?byKey[k]];
}

/// Número sendo digitado no controle (até 4 dígitos).
class NumberEntry {
  const NumberEntry([this.digits = '']);
  final String digits;

  NumberEntry add(String d) =>
      digits.length >= 4 ? this : NumberEntry(digits + d);

  int? get number => digits.isEmpty ? null : int.parse(digits);
}
