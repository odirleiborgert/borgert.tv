import 'dart:convert';

import 'package:http/http.dart' as http;

/// Trecho que dá para pular.
enum SkipKind { intro, recap, preview, credits }

/// "Pular abertura", "Pular resumo"…
String skipLabel(SkipKind k) => switch (k) {
  SkipKind.intro => 'Pular abertura',
  SkipKind.recap => 'Pular resumo',
  SkipKind.preview => 'Pular prévia',
  SkipKind.credits => 'Pular créditos',
};

class SkipSegment {
  const SkipSegment(this.kind, this.start, this.end);
  final SkipKind kind;
  final Duration start;

  /// null = vai até o fim do vídeo.
  final Duration? end;

  /// Fim real (com a duração do vídeo).
  Duration endIn(Duration duration) => end ?? duration;

  @override
  bool operator ==(Object other) =>
      other is SkipSegment &&
      other.kind == kind &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(kind, start, end);

  @override
  String toString() => 'SkipSegment($kind, $start–$end)';
}

/// Lê a resposta da API v2 do TheIntroDB. Trechos sem sentido são ignorados.
List<SkipSegment> parseIntroDb(Map<String, dynamic> json) {
  final out = <SkipSegment>[];
  for (final kind in SkipKind.values) {
    final list = json[kind.name];
    if (list is! List) continue;
    for (final s in list) {
      if (s is! Map) continue;
      final start = s['start_ms'], end = s['end_ms'];
      if (start != null && start is! num) continue;
      if (end != null && end is! num) continue;
      final a = Duration(milliseconds: (start as num?)?.round() ?? 0);
      final b = end == null ? null : Duration(milliseconds: end.round());
      if (b != null && b <= a) continue;
      // Créditos sem fim são normais; abertura sem fim não.
      if (b == null && kind != SkipKind.credits) continue;
      out.add(SkipSegment(kind, a, b));
    }
  }
  out.sort((x, y) => x.start.compareTo(y.start));
  return out;
}

/// Trecho em que [position] está agora; null fora deles ou sem duração.
SkipSegment? segmentAt(
  List<SkipSegment> segments,
  Duration position,
  Duration duration,
) {
  if (duration <= Duration.zero) return null;
  for (final s in segments) {
    // Os últimos 2 s não contam: pular dali não adianta.
    final end = s.endIn(duration) - const Duration(seconds: 2);
    if (position >= s.start && position < end) return s;
  }
  return null;
}

/// API pública do TheIntroDB (sem chave).
class IntroDbClient {
  IntroDbClient(this._client);
  final http.Client _client;

  static const _api = 'https://api.theintrodb.org/v2/media';

  /// Trechos do filme ou episódio; lista vazia sem dados ou sem rede.
  Future<List<SkipSegment>> fetch(
    int tmdbId, {
    int? season,
    int? episode,
  }) async {
    final uri = Uri.parse(_api).replace(
      queryParameters: {
        'tmdb_id': '$tmdbId',
        if (season != null) 'season': '$season',
        if (episode != null) 'episode': '$episode',
      },
    );
    try {
      final res = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return const [];
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      return body is Map<String, dynamic> ? parseIntroDb(body) : const [];
    } catch (_) {
      return const [];
    }
  }
}
