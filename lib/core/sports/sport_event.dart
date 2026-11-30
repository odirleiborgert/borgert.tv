/// Situação de um jogo.
enum SportStatus { scheduled, live, ended }

/// Um time (ou atleta) com o escudo, quando houver.
class SportTeam {
  const SportTeam(this.name, {this.logo});
  final String name;
  final String? logo;
}

/// Um jogo da agenda de esportes.
class SportEvent {
  const SportEvent({
    required this.id,
    required this.league,
    required this.home,
    required this.away,
    required this.start,
    this.status = SportStatus.scheduled,
    this.leagueLogo,
    this.sport,
    this.homeScore,
    this.awayScore,
    this.clock,
    this.channelNames = const [],
  });

  /// Id na fonte ("365:4902396" ou "saimo:…").
  final String id;
  final String league;
  final String? leagueLogo;

  /// Esporte ("Futebol", "Basquete"…), quando a fonte informa.
  final String? sport;
  final SportTeam home;
  final SportTeam away;
  final DateTime start;
  final SportStatus status;

  /// Placar ("3"); nulo antes do jogo.
  final String? homeScore;
  final String? awayScore;

  /// Tempo de jogo ("80'", "Int.").
  final String? clock;

  /// Canais onde passa, como a fonte escreve ("SporTV 2", "cazetv").
  final List<String> channelNames;

  bool get hasScore => homeScore != null && awayScore != null;

  SportEvent copyWith({
    SportStatus? status,
    String? homeScore,
    String? awayScore,
    String? clock,
    List<String>? channelNames,
  }) => SportEvent(
    id: id,
    league: league,
    leagueLogo: leagueLogo,
    sport: sport,
    home: home,
    away: away,
    start: start,
    status: status ?? this.status,
    homeScore: homeScore ?? this.homeScore,
    awayScore: awayScore ?? this.awayScore,
    clock: clock ?? this.clock,
    channelNames: channelNames ?? this.channelNames,
  );
}

/// Grupos da agenda, na ordem da tela.
enum SportSection {
  live('Ao vivo agora'),
  today('Hoje'),
  tomorrow('Amanhã'),
  later('Próximos dias');

  const SportSection(this.title);
  final String title;
}

/// Jogo que não começou e já devia ter acabado: dado velho, some.
const _staleAfter = Duration(hours: 4);

/// Separa os jogos em Ao vivo / Hoje / Amanhã / Próximos dias, por horário.
/// Encerrados (e agendados que ficaram para trás) não aparecem.
List<(SportSection, List<T>)> groupSportEvents<T>(
  List<T> items,
  SportEvent Function(T) eventOf,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = today.add(const Duration(days: 1));
  final sections = <SportSection, List<T>>{};
  final sorted = [...items]
    ..sort((a, b) => eventOf(a).start.compareTo(eventOf(b).start));
  for (final item in sorted) {
    final e = eventOf(item);
    if (e.status == SportStatus.ended) continue;
    final start = e.start.toLocal();
    final SportSection s;
    if (e.status == SportStatus.live) {
      s = SportSection.live;
    } else {
      if (now.difference(start) > _staleAfter) continue;
      final day = DateTime(start.year, start.month, start.day);
      s = day.isAfter(tomorrow)
          ? SportSection.later
          : day == tomorrow
          ? SportSection.tomorrow
          : SportSection.today;
    }
    sections.putIfAbsent(s, () => []).add(item);
  }
  return [
    for (final s in SportSection.values)
      if (sections[s] case final list?) (s, list),
  ];
}
