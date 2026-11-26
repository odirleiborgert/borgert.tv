import 'vod_catalog.dart';

/// Visto: passou de 90 % ou falta menos de 2 min.
bool isWatched(Duration position, Duration duration) {
  if (duration <= Duration.zero) return false;
  return position.inMilliseconds >= duration.inMilliseconds * 0.9 ||
      duration - position < const Duration(minutes: 2);
}

/// Abaixo disso não entra no Continuar assistindo.
const kMinProgress = Duration(seconds: 30);

/// Onde a pessoa parou em um filme ou episódio.
class WatchEntry {
  const WatchEntry({
    required this.key,
    required this.position,
    required this.duration,
    required this.updatedAt,
    required this.url,
    this.seriesKey,
  });

  final String key;
  final Duration position;
  final Duration duration;
  final DateTime updatedAt;

  /// Reserva, caso a chave mude.
  final String url;
  final String? seriesKey;

  bool get watched => isWatched(position, duration);

  double get fraction => duration <= Duration.zero
      ? 0
      : (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);

  Map<String, dynamic> toJson() => {
    'p': position.inMilliseconds,
    'd': duration.inMilliseconds,
    'at': updatedAt.toUtc().toIso8601String(),
    'url': url,
    if (seriesKey != null) 's': seriesKey,
  };

  factory WatchEntry.fromJson(String key, Map<String, dynamic> j) => WatchEntry(
    key: key,
    position: Duration(milliseconds: j['p'] as int),
    duration: Duration(milliseconds: j['d'] as int),
    updatedAt: DateTime.parse(j['at'] as String).toLocal(),
    url: j['url'] as String? ?? '',
    seriesKey: j['s'] as String?,
  );
}

/// Progresso de tudo que foi assistido (imutável).
class WatchHistory {
  const WatchHistory({required this.entries, required this.dismissed});

  static const empty = WatchHistory(entries: {}, dismissed: {});

  final Map<String, WatchEntry> entries;

  /// Itens tirados do Continuar (chave do filme/série → quando).
  final Map<String, DateTime> dismissed;

  WatchEntry? operator [](String key) => entries[key];

  WatchHistory record(WatchEntry e) =>
      WatchHistory(entries: {...entries, e.key: e}, dismissed: dismissed);

  WatchHistory dismiss(String key, DateTime at) =>
      WatchHistory(entries: entries, dismissed: {...dismissed, key: at});

  bool _isDismissed(String key, DateTime lastActivity) {
    final d = dismissed[key];
    return d != null && !lastActivity.isAfter(d);
  }

  Map<String, dynamic> toJson() => {
    'entries': {for (final e in entries.values) e.key: e.toJson()},
    'dismissed': {
      for (final d in dismissed.entries)
        d.key: d.value.toUtc().toIso8601String(),
    },
  };

  factory WatchHistory.fromJson(Map<String, dynamic> j) => WatchHistory(
    entries: {
      for (final e in (j['entries'] as Map? ?? const {}).entries)
        e.key as String: WatchEntry.fromJson(
          e.key as String,
          Map<String, dynamic>.from(e.value as Map),
        ),
    },
    dismissed: {
      for (final d in (j['dismissed'] as Map? ?? const {}).entries)
        d.key as String: DateTime.parse(d.value as String).toLocal(),
    },
  );
}

/// Episódio seguinte que existe na lista (pula buracos, vira de temporada).
VodEpisode? nextEpisodeAfter(VodSeries s, VodEpisode ep) {
  var found = false;
  for (final season in s.seasons.values) {
    for (final e in season) {
      if (found) return e;
      if (e.season == ep.season && e.episode == ep.episode) found = true;
    }
  }
  return null;
}

/// Para onde o Continuar da série leva: o último episódio mexido se não
/// terminou (com a posição), senão o seguinte; null se terminou a série.
({VodEpisode episode, WatchEntry? resume})? seriesTarget(
  VodSeries s,
  WatchHistory h,
) {
  final last = _lastOfSeries(s, h);
  if (last == null) return null;
  final (ep, entry) = last;
  if (!entry.watched) return (episode: ep, resume: entry);
  final next = nextEpisodeAfter(s, ep);
  return next == null ? null : (episode: next, resume: null);
}

(VodEpisode, WatchEntry)? _lastOfSeries(VodSeries s, WatchHistory h) {
  (VodEpisode, WatchEntry)? best;
  for (final season in s.seasons.values) {
    for (final ep in season) {
      final e = h[ep.key];
      if (e != null &&
          (best == null || e.updatedAt.isAfter(best.$2.updatedAt))) {
        best = (ep, e);
      }
    }
  }
  return best;
}

sealed class ContinueItem {
  const ContinueItem();
  DateTime get updatedAt;
}

class ContinueMovie extends ContinueItem {
  const ContinueMovie(this.movie, this.entry);
  final VodMovie movie;
  final WatchEntry entry;
  @override
  DateTime get updatedAt => entry.updatedAt;
}

class ContinueSeries extends ContinueItem {
  const ContinueSeries(this.series, this.episode, this.resume, this.updatedAt);
  final VodSeries series;
  final VodEpisode episode;
  final WatchEntry? resume;
  @override
  final DateTime updatedAt;
}

List<ContinueMovie> continueMovies(VodCatalog c, WatchHistory h) {
  final out = <ContinueMovie>[];
  for (final e in h.entries.values) {
    if (e.seriesKey != null || e.watched || e.position < kMinProgress) continue;
    if (h._isDismissed(e.key, e.updatedAt)) continue;
    final m = c.movieByKey(e.key);
    if (m != null) out.add(ContinueMovie(m, e));
  }
  out.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  return out;
}

List<ContinueSeries> continueSeries(VodCatalog c, WatchHistory h) {
  final latest = <String, DateTime>{};
  for (final e in h.entries.values) {
    final sk = e.seriesKey;
    if (sk == null) continue;
    final cur = latest[sk];
    if (cur == null || e.updatedAt.isAfter(cur)) latest[sk] = e.updatedAt;
  }
  final out = <ContinueSeries>[];
  for (final MapEntry(key: sk, value: at) in latest.entries) {
    if (h._isDismissed(sk, at)) continue;
    final s = c.seriesByKey(sk);
    if (s == null) continue;
    final t = seriesTarget(s, h);
    if (t == null) continue;
    // Só entra se algum episódio passou de 30 s (ou foi visto).
    final touched = h.entries.values.any(
      (e) => e.seriesKey == sk && (e.watched || e.position >= kMinProgress),
    );
    if (!touched) continue;
    final r = t.resume;
    out.add(
      ContinueSeries(
        s,
        t.episode,
        r != null && r.position >= kMinProgress ? r : null,
        at,
      ),
    );
  }
  out.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  return out;
}
