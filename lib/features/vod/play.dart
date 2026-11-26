import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/vod_providers.dart';
import '../../core/vod/vod_catalog.dart';
import '../../core/vod/watch_history.dart';
import '../player/playable.dart';

/// "T1 · E03"
String episodeLabel(VodEpisode ep) =>
    'T${ep.season} · E${ep.episode.toString().padLeft(2, '0')}';

/// Versão preferida do título (última escolhida → Dublado → Legendado…).
Future<VodSource> preferredSource(
  ProviderContainer c,
  String titleKey,
  List<VodSource> sources,
) async {
  final prefs = await c.read(preferredVersionProvider.future);
  return orderSources(sources, prefs[titleKey]).first;
}

Playable moviePlayable(
  VodMovie m,
  VodSource source, {
  String? title,
  Duration startAt = Duration.zero,
}) => Playable(
  title: title ?? m.name,
  source: source,
  progressKey: m.key,
  startAt: startAt,
);

/// Episódio com o próximo já encadeado (usa a versão preferida da série).
Playable episodePlayable(
  ProviderContainer c,
  VodSeries s,
  VodEpisode ep,
  VodSource source, {
  String? title,
  Duration startAt = Duration.zero,
}) {
  final next = nextEpisodeAfter(s, ep);
  return Playable(
    title: title ?? s.name,
    subtitle: episodeLabel(ep),
    source: source,
    progressKey: ep.key,
    seriesKey: s.key,
    startAt: startAt,
    nextLabel: next == null ? null : '${s.name} · ${episodeLabel(next)}',
    next: next == null
        ? null
        : () async => episodePlayable(
            c,
            s,
            next,
            await preferredSource(c, s.key, next.sources),
            title: title,
          ),
  );
}
