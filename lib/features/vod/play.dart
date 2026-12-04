import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/media_extras.dart';
import '../../app/watch_providers.dart';
import '../../widgets/focusable_tile.dart';

import '../../app/vod_providers.dart';
import '../../core/playlist_loader.dart';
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

/// As outras versões, na ordem padrão (Dublado → Legendado → demais).
List<VodSource> otherSources(List<VodSource> all, VodSource current) => [
  for (final s in orderSources(all, null))
    if (s.url != current.url) s,
];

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
  media: VodMedia.movie(m.key),
  alternatives: otherSources(m.sources, source),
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
    media: VodMedia.episode(s.key, ep.season, ep.episode),
    alternatives: otherSources(ep.sources, source),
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

/// Contexto que continua valendo enquanto o app está aberto: o do Navigator.
/// O botão que pediu o vídeo pode sair da tela no meio (o destaque do topo
/// troca de título sozinho com o diálogo de versões aberto).
BuildContext stableContext(BuildContext context) =>
    Navigator.of(context).context;

/// Uma versão: devolve direto. Várias: pergunta, com a preferida em primeiro,
/// e lembra a escolha para o título.
Future<VodSource?> chooseSource(
  BuildContext context,
  WidgetRef ref,
  String titleKey,
  List<VodSource> sources,
) async {
  if (sources.length == 1) return sources.single;
  final c = ProviderScope.containerOf(context);
  final nav = stableContext(context);
  final prefs = await c.read(preferredVersionProvider.future);
  final ordered = orderSources(sources, prefs[titleKey]);
  if (!nav.mounted) return null;
  final picked = await showDialog<VodSource>(
    context: nav,
    builder: (ctx) => SimpleDialog(
      title: const Text('Escolha a versão'),
      children: [
        for (var i = 0; i < ordered.length; i++)
          SimpleDialogOption(
            child: FocusableTile(
              autofocus: i == 0,
              onSelect: () => Navigator.pop(ctx, ordered[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Text(ordered[i].label),
              ),
            ),
          ),
      ],
    ),
  );
  if (picked != null) {
    await c
        .read(preferredVersionProvider.notifier)
        .choose(titleKey, picked.label);
  }
  return picked;
}

/// Filme em andamento (para "Continuar"); null = começa do início.
WatchEntry? movieResume(WidgetRef ref, VodMovie m) {
  final e = ref.read(watchHistoryProvider).value?[m.key];
  return e != null && !e.watched && e.position >= kMinProgress ? e : null;
}

/// Ação principal de um filme: continua de onde parou (versão preferida)
/// ou toca do início (pergunta a versão se houver várias).
Future<void> playMovie(
  BuildContext context,
  WidgetRef ref,
  VodMovie m, {
  String? title,
  bool resume = true,
}) async {
  final c = ProviderScope.containerOf(context);
  final nav = stableContext(context);
  final entry = resume ? movieResume(ref, m) : null;
  final VodSource? src = entry != null
      ? await preferredSource(c, m.key, m.sources)
      : await chooseSource(context, ref, m.key, m.sources);
  if (src == null || !nav.mounted) return;
  await c.read(playVodProvider)(
    nav,
    moviePlayable(
      m,
      src,
      title: title,
      startAt: entry?.position ?? Duration.zero,
    ),
  );
}

/// Ação principal de uma série: segue do Continuar (episódio certo, versão
/// preferida) ou começa no primeiro episódio.
Future<void> playSeries(
  BuildContext context,
  WidgetRef ref,
  VodSeries series, {
  String? title,
  bool resume = true,
}) async {
  final c = ProviderScope.containerOf(context);
  var s = series;
  // Série Xtream ainda sem episódios: busca antes de tocar.
  if (s.xtreamId != null && s.seasons.isEmpty) {
    try {
      s = await seriesWithEpisodes(c, s);
    } on PlaylistLoadException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (!context.mounted) return;
  }
  final history = ref.read(watchHistoryProvider).value ?? WatchHistory.empty;
  final target = resume ? seriesTarget(s, history) : null;
  if (target != null) {
    final r = target.resume;
    final src = await preferredSource(c, s.key, target.episode.sources);
    if (!context.mounted) return;
    await ref.read(playVodProvider)(
      context,
      episodePlayable(
        c,
        s,
        target.episode,
        src,
        title: title,
        startAt: r != null && r.position >= kMinProgress
            ? r.position
            : Duration.zero,
      ),
    );
    return;
  }
  final first = s.seasons.values.first.first;
  final nav = stableContext(context);
  final src = await chooseSource(context, ref, s.key, first.sources);
  if (src == null || !nav.mounted) return;
  await c.read(playVodProvider)(
    nav,
    episodePlayable(c, s, first, src, title: title),
  );
}
