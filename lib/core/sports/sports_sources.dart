import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'sport_event.dart';

/// Falha ao buscar a agenda (rede, servidor fora, formato inesperado).
class SportsLoadException implements Exception {
  const SportsLoadException(this.message);
  final String message;
  @override
  String toString() => message;
}

const _timeout = Duration(seconds: 20);
const _headers = {
  // Os servidores recusam clientes sem cara de navegador.
  'User-Agent':
      'Mozilla/5.0 (Linux; Android 10) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0 Safari/537.36',
  'Accept': 'application/json',
};

Future<Object?> _getJson(http.Client client, Uri uri) async {
  final http.Response r;
  try {
    r = await client.get(uri, headers: _headers).timeout(_timeout);
  } on TimeoutException {
    throw const SportsLoadException('O servidor da agenda não respondeu');
  } catch (_) {
    throw const SportsLoadException('Sem conexão com o servidor da agenda');
  }
  if (r.statusCode != 200) {
    throw SportsLoadException('Agenda indisponível (${r.statusCode})');
  }
  try {
    return jsonDecode(utf8.decode(r.bodyBytes));
  } on FormatException {
    throw const SportsLoadException('A agenda veio num formato inesperado');
  }
}

String _two(int v) => v.toString().padLeft(2, '0');

/// Placar do 365Scores (3.0 → "3"; -1 = sem placar).
String? _score(Object? v) {
  if (v is! num || v < 0) return null;
  return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

/// Agenda do 365Scores (a mesma que o site deles usa), com os canais do
/// Brasil de cada jogo.
class Scores365 {
  Scores365(this._client, {this.base = 'https://webws.365scores.com/web'});
  final http.Client _client;
  final String base;

  static const _query = {
    'appTypeId': '5',
    'langId': '31', // português
    'timezoneName': 'America/Sao_Paulo',
    'userCountryId': '21', // Brasil: canais brasileiros
  };

  Uri _uri(String path, Map<String, String> extra) =>
      Uri.parse('$base/$path').replace(queryParameters: {..._query, ...extra});

  static String _date(DateTime d) =>
      '${_two(d.day)}/${_two(d.month)}/${d.year}';

  /// Jogos entre [from] e [to] (dias inteiros) que têm canal no Brasil.
  /// Ainda sem os nomes dos canais: ver [channels].
  Future<List<SportEvent>> schedule(DateTime from, DateTime to) async {
    final json = await _getJson(
      _client,
      _uri('games/allscores/', {
        'startDate': _date(from),
        'endDate': _date(to),
        'showOdds': 'false',
      }),
    );
    return parse365Games(json, onlyWithTv: true);
  }

  /// Canais do Brasil onde o jogo passa ("SporTV 2", "CazéTV").
  Future<List<String>> channels(String gameId) async {
    final json = await _getJson(
      _client,
      _uri('game/', {'gameId': gameId.replaceFirst('365:', '')}),
    );
    if (json is! Map || json['game'] is! Map) {
      throw const SportsLoadException('A agenda veio num formato inesperado');
    }
    final tv = (json['game'] as Map)['tvNetworks'];
    if (tv is! List) return const [];
    return [for (final n in tv.whereType<Map>()) ?_text(n['name'])];
  }

  /// Placar e situação atuais destes jogos (uma consulta só).
  Future<List<SportEvent>> games(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final json = await _getJson(
      _client,
      _uri('games/', {
        'games': ids.map((i) => i.replaceFirst('365:', '')).join(','),
      }),
    );
    return parse365Games(json);
  }
}

const _img =
    'https://imagecache.365scores.com/image/upload/'
    'f_png,w_64,h_64,c_limit,q_auto:best,dpr_2';

/// Lê a resposta de jogos do 365Scores.
List<SportEvent> parse365Games(Object? json, {bool onlyWithTv = false}) {
  if (json is! Map || json['games'] is! List) {
    throw const SportsLoadException('A agenda veio num formato inesperado');
  }
  final sports = <Object?, String>{
    for (final s in ((json['sports'] as List?) ?? const []).whereType<Map>())
      s['id']: ?_text(s['name']),
  };
  final comps = <Object?, Map>{
    for (final c in (json['competitions'] as List?) ?? const [])
      if (c is Map) c['id']: c,
  };
  final out = <SportEvent>[];
  for (final g in json['games'] as List) {
    if (g is! Map) continue;
    if (onlyWithTv && g['hasTVNetworks'] != true) continue;
    final start = DateTime.tryParse('${g['startTime']}');
    final home = g['homeCompetitor'];
    final away = g['awayCompetitor'];
    if (start == null || home is! Map || away is! Map) continue;
    SportTeam team(Map c) => SportTeam(
      '${c['name'] ?? ''}',
      logo: c['id'] == null
          ? null
          : '$_img,d_Competitors:default1.png/'
                'v${c['imageVersion'] ?? 1}/Competitors/${c['id']}',
    );
    final comp = comps[g['competitionId']];
    final status = switch (g['statusGroup']) {
      3 => SportStatus.live,
      4 => SportStatus.ended,
      _ => SportStatus.scheduled,
    };
    out.add(
      SportEvent(
        id: '365:${g['id']}',
        league:
            _text(g['competitionDisplayName']) ??
            _text(comp?['name']) ??
            'Esportes',
        leagueLogo: comp == null
            ? null
            : '$_img,d_Countries:Round:${comp['countryId']}.png/'
                  'v${comp['imageVersion'] ?? 1}/Competitions/${comp['id']}',
        sport: sports[g['sportId']],
        home: team(home),
        away: team(away),
        start: start,
        status: status,
        homeScore: status == SportStatus.scheduled
            ? null
            : _score(home['score']),
        awayScore: status == SportStatus.scheduled
            ? null
            : _score(away['score']),
        clock: _text(g['gameTimeDisplay']) ?? _text(g['shortStatusText']),
      ),
    );
  }
  return out;
}

/// Reserva: a agenda que o SaimoTV publica (mesmos jogos, canais com o
/// nome curto deles: "sportv-2", "premiere-clubes").
class SaimoSchedule {
  SaimoSchedule(
    this._client, {
    this.url = 'https://saimo-tv.pages.dev/eventos-extra.json',
  });
  final http.Client _client;
  final String url;

  Future<List<SportEvent>> load() async =>
      parseSaimoEvents(await _getJson(_client, Uri.parse(url)));
}

/// Lê o `eventos-extra.json` do SaimoTV.
List<SportEvent> parseSaimoEvents(Object? json) {
  if (json is! List) {
    throw const SportsLoadException('A agenda veio num formato inesperado');
  }
  final out = <SportEvent>[];
  for (final e in json) {
    if (e is! Map) continue;
    final start = DateTime.tryParse('${e['time_start']}');
    final teams = e['teams'];
    if (start == null || teams is! Map) continue;
    final home = teams['home'];
    final away = teams['away'];
    if (home is! Map || away is! Map) continue;
    final league = e['league'] is Map ? e['league'] as Map : const {};
    final status = switch (e['estado']) {
      'in' => SportStatus.live,
      'post' => SportStatus.ended,
      _ => SportStatus.scheduled,
    };
    final score = _text(e['placar'])?.split(RegExp(r'\s*x\s*'));
    final hasScore = status != SportStatus.scheduled && score?.length == 2;
    out.add(
      SportEvent(
        id: 'saimo:${e['time_start']}|${home['name']}|${away['name']}',
        // "Brasil, Brasileirão - 38ª rodada" → "Brasileirão - 38ª rodada".
        league:
            _text(league['name'])?.replaceFirst(RegExp(r'^[^,]+,\s*'), '') ??
            'Esportes',
        leagueLogo: _text(league['image']),
        home: SportTeam('${home['name'] ?? ''}', logo: _text(home['image'])),
        away: SportTeam('${away['name'] ?? ''}', logo: _text(away['image'])),
        start: start,
        status: status,
        homeScore: hasScore ? score![0] : null,
        awayScore: hasScore ? score![1] : null,
        clock: _text(e['tempo']),
        channelNames: [
          for (final p in (e['players'] as List?) ?? const [])
            if (p is String && p.contains('/')) p.split('/').last,
        ],
      ),
    );
  }
  return out;
}
