import 'programme.dart';

const kEpgMaxAge = Duration(hours: 12);

/// Fração já exibida do programa (0..1).
double progressOf(Programme p, DateTime now) {
  final total = p.stop.difference(p.start).inSeconds;
  if (total <= 0) return 0;
  final done = now.difference(p.start).inSeconds;
  return (done / total).clamp(0.0, 1.0);
}

/// Guia já ligado aos canais da lista (chave = channel.url).
class EpgGuide {
  const EpgGuide({
    required this.sourceUrl,
    required this.fetchedAt,
    required this.byChannel,
  });

  final String sourceUrl;
  final DateTime fetchedAt;
  final Map<String, List<Programme>> byChannel;

  /// O último que começou e ainda não terminou (resolve sobreposições).
  Programme? nowFor(String url, DateTime now) {
    Programme? found;
    for (final p in byChannel[url] ?? const <Programme>[]) {
      if (p.start.isAfter(now)) break;
      if (now.isBefore(p.stop)) found = p;
    }
    return found;
  }

  Programme? nextFor(String url, DateTime now) {
    for (final p in byChannel[url] ?? const <Programme>[]) {
      if (p.start.isAfter(now)) return p;
    }
    return null;
  }

  /// Os próximos [n] programas que começam depois de [now].
  List<Programme> upcomingFor(String url, DateTime now, int n) => [
    for (final p in byChannel[url] ?? const <Programme>[])
      if (p.start.isAfter(now)) p,
  ].take(n).toList();

  /// Programas do dia local de [now], incluindo os que cruzam a meia-noite.
  List<Programme> dayFor(String url, DateTime now) {
    final l = now.toLocal();
    final dayStart = DateTime(l.year, l.month, l.day);
    final dayEnd = DateTime(l.year, l.month, l.day + 1);
    return [
      for (final p in byChannel[url] ?? const <Programme>[])
        if (p.stop.isAfter(dayStart) && p.start.isBefore(dayEnd)) p,
    ];
  }

  bool isStale(String url, DateTime now) =>
      url != sourceUrl || now.difference(fetchedAt) > kEpgMaxAge;

  int get channelCount => byChannel.length;

  Map<String, dynamic> toJson() => {
    'sourceUrl': sourceUrl,
    'fetchedAt': fetchedAt.toUtc().toIso8601String(),
    'byChannel': {
      for (final e in byChannel.entries)
        e.key: [for (final p in e.value) p.toJson()],
    },
  };

  factory EpgGuide.fromJson(Map<String, dynamic> j) => EpgGuide(
    sourceUrl: j['sourceUrl'] as String,
    fetchedAt: DateTime.parse(j['fetchedAt'] as String),
    byChannel: {
      for (final e in (j['byChannel'] as Map<String, dynamic>).entries)
        e.key: [
          for (final p in e.value as List)
            Programme.fromJson(p as Map<String, dynamic>),
        ],
    },
  );
}
