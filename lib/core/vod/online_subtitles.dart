import 'dart:convert';

import 'package:http/http.dart' as http;

/// Uma legenda encontrada na internet.
class OnlineSubtitle {
  const OnlineSubtitle({
    required this.url,
    required this.language,
    required this.label,
  });
  final String url;

  /// Código de 3 letras ("pob", "por", "eng"…).
  final String language;

  /// "Português (Brasil) · online 1"
  final String label;
}

/// Idiomas oferecidos, na ordem em que aparecem.
const _languages = {
  'pob': 'Português (Brasil)',
  'por': 'Português',
  'eng': 'Inglês',
  'spa': 'Espanhol',
};

const _perLanguage = 4;

/// Lê a resposta do addon: só os idiomas conhecidos, até 4 de cada, sem
/// endereços repetidos.
List<OnlineSubtitle> parseOnlineSubtitles(Map<String, dynamic> json) {
  final list = json['subtitles'];
  if (list is! List) return const [];
  final byLang = <String, List<String>>{};
  final seen = <String>{};
  for (final s in list) {
    if (s is! Map) continue;
    final url = s['url'], lang = s['lang'];
    if (url is! String || lang is! String) continue;
    if (!_languages.containsKey(lang) || !seen.add(url)) continue;
    final urls = byLang.putIfAbsent(lang, () => []);
    if (urls.length < _perLanguage) urls.add(url);
  }
  return [
    for (final MapEntry(key: lang, value: name) in _languages.entries)
      for (final (i, url) in (byLang[lang] ?? const <String>[]).indexed)
        OnlineSubtitle(
          url: url,
          language: lang,
          label: '$name · online ${i + 1}',
        ),
  ];
}

/// Addon público do OpenSubtitles (Stremio), sem chave; entrega em UTF-8.
class OnlineSubtitlesClient {
  OnlineSubtitlesClient(this._client);
  final http.Client _client;

  static const _api = 'https://opensubtitles-v3.strem.io/subtitles';

  /// Legendas do filme ([season] null) ou episódio; vazio sem rede.
  Future<List<OnlineSubtitle>> search(
    String imdbId, {
    int? season,
    int? episode,
  }) async {
    final path = season == null || episode == null
        ? 'movie/$imdbId.json'
        : 'series/$imdbId:$season:$episode.json';
    try {
      final res = await _client
          .get(Uri.parse('$_api/$path'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return const [];
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      return body is Map<String, dynamic>
          ? parseOnlineSubtitles(body)
          : const [];
    } catch (_) {
      return const [];
    }
  }
}
