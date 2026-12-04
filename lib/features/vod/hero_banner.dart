import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/theme.dart';
import '../../app/hero_provider.dart';
import '../../app/shell_providers.dart';
import '../../app/ui_scale.dart';
import '../../app/watch_providers.dart';
import '../../core/vod/watch_history.dart';
import '../../widgets/backdrop_image.dart';
import 'details_screen.dart';
import 'play.dart';
import 'vod_browse_screen.dart';

/// Altura do destaque para a tela atual.
double heroHeight(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  final phone = UiScale.of(context).isPhone;
  final scale = UiScale.of(context);
  // Mínimo: barra de abas + título, dados, sinopse e botões cabem.
  final minimum = kTopBarHeight * scale.factor + scale(phone ? 330 : 360);
  return max(size.height * (phone ? 0.52 : 0.62), minimum);
}

/// Destaque grande no topo de Filmes e Séries (estilo cinema).
class HeroBanner extends ConsumerWidget {
  const HeroBanner({
    super.key,
    required this.pick,
    this.autofocus = true,
    this.focusNode,
    this.onPrev,
    this.onNext,
    this.bottomInset = 0,
  });
  final HeroPick pick;
  final bool autofocus;

  /// Foco do botão Assistir (o carrossel move o foco para o novo destaque).
  final FocusNode? focusNode;

  /// Carrossel: ← em Assistir e → em "Mais informações".
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  /// Espaço extra embaixo (pontinhos do carrossel).
  final double bottomInset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scale = UiScale.of(context);
    final i = pick.info;
    final m = pick.movie, s = pick.series;
    final history = ref.watch(watchHistoryProvider).value ?? WatchHistory.empty;
    final resuming = m != null
        ? movieResume(ref, m) != null
        : seriesTarget(s!, history) != null;
    // Nome da lista: o do TMDB pode vir no idioma original (ex.: chinês).
    final title = pick.name;
    final year = m?.year ?? s?.year ?? i?.year;
    final meta = [
      if (year != null) '$year',
      if (i != null && i.genres.isNotEmpty) i.genres.take(2).join(', '),
      if (i?.rating != null && i!.rating! > 0) formatRating(i.rating!),
      if (m != null && i?.runtime != null && i!.runtime! > 0)
        formatRuntime(i.runtime!),
      if (s != null && s.seasons.isNotEmpty)
        '${s.seasons.length} temporada${s.seasons.length > 1 ? 's' : ''}',
    ].join('  ·  ');
    final textWidth = scale.isPhone
        ? double.infinity
        : MediaQuery.sizeOf(context).width * 0.45;

    void openDetails() =>
        m != null ? openMovie(context, m) : openSeries(context, s!);

    return SizedBox(
      height: heroHeight(context),
      child: Stack(
        fit: StackFit.expand,
        children: [
          BackdropImage(
            url: scale.isTv ? i?.backdropUrlLarge : i?.backdropUrl,
            leftFade: !scale.isPhone,
            fallback: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [
                    Color(0x55E50914),
                    Color(0x33B20710),
                    Brand.background,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: scale(40),
            right: scale(40),
            bottom: scale(36) + bottomInset,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: textWidth),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: scale(scale.isPhone ? 30 : 44),
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                        height: 1.05,
                        shadows: const [
                          Shadow(blurRadius: 12, color: Colors.black54),
                        ],
                      ),
                    ),
                    if (meta.isNotEmpty) ...[
                      SizedBox(height: scale(8)),
                      Text(
                        meta,
                        style: TextStyle(
                          fontSize: scale(14),
                          color: Brand.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (i?.overview != null) ...[
                      SizedBox(height: scale(10)),
                      Text(
                        i!.overview!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: scale(15), height: 1.35),
                      ),
                    ],
                    SizedBox(height: scale(18)),
                    Focus(
                      // Voltando ao destaque pelo controle: rola até o topo
                      // (os botões não ficam escondidos sob a barra).
                      canRequestFocus: false,
                      skipTraversal: true,
                      onFocusChange: (f) {
                        if (!f) return;
                        final pos = Scrollable.maybeOf(context)?.position;
                        if (pos != null && pos.pixels > 0) {
                          pos.animateTo(
                            0,
                            duration: Brand.normal,
                            curve: Curves.easeOutCubic,
                          );
                        }
                      },
                      child: Wrap(
                        spacing: scale(12),
                        runSpacing: scale(8),
                        children: [
                          _Edge(
                            arrow: LogicalKeyboardKey.arrowLeft,
                            onArrow: onPrev,
                            child: FilledButton.icon(
                              style: playButtonStyle,
                              autofocus: autofocus,
                              focusNode: focusNode,
                              onPressed: () => m != null
                                  ? playMovie(context, ref, m, title: title)
                                  : playSeries(context, ref, s!, title: title),
                              icon: const Icon(Icons.play_arrow),
                              label: Text(resuming ? 'Continuar' : 'Assistir'),
                            ),
                          ),
                          _Edge(
                            arrow: LogicalKeyboardKey.arrowRight,
                            onArrow: onNext,
                            child: OutlinedButton.icon(
                              onPressed: openDetails,
                              icon: const Icon(Icons.info_outline),
                              label: const Text('Mais informações'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Seta para fora do botão (sem vizinho daquele lado) troca o destaque.
class _Edge extends StatelessWidget {
  const _Edge({
    required this.arrow,
    required this.onArrow,
    required this.child,
  });
  final LogicalKeyboardKey arrow;
  final VoidCallback? onArrow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final f = onArrow;
    if (f == null) return child;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent && e.logicalKey == arrow) {
          f();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: child,
    );
  }
}
