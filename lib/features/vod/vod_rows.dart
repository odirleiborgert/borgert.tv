import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/ui_scale.dart';
import '../../app/watch_providers.dart';
import '../../core/vod/vod_catalog.dart';
import '../../core/vod/watch_history.dart';
import '../player/playable.dart';
import 'play.dart';
import 'poster_card.dart';
import 'vod_browse_screen.dart';

/// Fileira com título e capas roláveis de lado.
class PosterRow extends StatefulWidget {
  const PosterRow({
    super.key,
    required this.title,
    required this.children,
    this.wide = false,
    this.height,
  });
  final String title;

  /// Altura da faixa de cartões (padrão: capas ou cartões 16:9).
  final double? height;
  final List<Widget> children;

  /// Cartões 16:9 (Continuar assistindo).
  final bool wide;

  @override
  State<PosterRow> createState() => _PosterRowState();
}

class _PosterRowState extends State<PosterRow> {
  /// Captura as teclas enquanto uma capa da fileira tem o foco.
  final _node = FocusNode(
    debugLabel: 'fileira',
    canRequestFocus: false,
    skipTraversal: true,
  );

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  /// ←/→ só andam dentro da fileira: no fim de um lado, para (não pula de
  /// categoria). ↑/↓ seguem trocando de fileira normalmente.
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final dir = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => TraversalDirection.left,
      LogicalKeyboardKey.arrowRight => TraversalDirection.right,
      _ => null,
    };
    if (dir == null) return KeyEventResult.ignored;
    final before = FocusManager.instance.primaryFocus;
    final moved = before?.focusInDirection(dir) ?? false;
    // O foco muda num microtask: se saiu da fileira (ou não mexeu), volta.
    scheduleMicrotask(() {
      if (!mounted) return;
      final after = FocusManager.instance.primaryFocus;
      if (!moved || after == null || !after.ancestors.contains(_node)) {
        before?.requestFocus();
      }
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final scale = UiScale.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(scale.edge, scale(14), scale.edge, 0),
          child: Text(
            widget.title,
            style: TextStyle(fontSize: scale(17), fontWeight: FontWeight.w700),
          ),
        ),
        SizedBox(
          height: widget.height ?? posterRowHeight(context, wide: widget.wide),
          child: Focus(
            focusNode: _node,
            onKeyEvent: _onKey,
            child: FocusTraversalGroup(
              child: ListView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: EdgeInsets.symmetric(
                  horizontal: scale.edge - scale(6),
                ),
                children: widget.children,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Cartão largo do Continuar assistindo: toca do ponto, e remove (com
/// confirmação) pelo Delete/menu.
Widget continueCard(BuildContext context, WidgetRef ref, ContinueItem item) =>
    switch (item) {
      ContinueMovie(:final movie, :final entry) => PosterCard.movie(
        wide: true,
        key: ValueKey('c:${movie.key}'),
        movie: movie,
        progress: entry.fraction,
        onSelect: () => _resumeMovie(context, ref, item),
        onRemove: () => _confirmRemove(context, ref, movie.key),
      ),
      ContinueSeries(:final series, :final episode, :final resume) =>
        PosterCard.series(
          wide: true,
          key: ValueKey('c:${series.key}'),
          series: series,
          progress: resume?.fraction,
          caption: episodeLabel(episode),
          onSelect: () => _resumeSeries(context, ref, item),
          onRemove: () => _confirmRemove(context, ref, series.key),
        ),
    };

/// Cartão de favorito (filme ou série, 16:9): abre a ficha.
Widget favoriteCard(BuildContext context, Object item) => switch (item) {
  VodMovie m => PosterCard.movie(
    wide: true,
    key: ValueKey('f:${m.key}'),
    movie: m,
    onSelect: () => openMovie(context, m),
  ),
  VodSeries s => PosterCard.series(
    wide: true,
    key: ValueKey('f:${s.key}'),
    series: s,
    onSelect: () => openSeries(context, s),
  ),
  _ => throw ArgumentError(item),
};

Future<void> _confirmRemove(
  BuildContext context,
  WidgetRef ref,
  String key,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Remover de Continuar assistindo?'),
      content: const Text('O progresso fica guardado.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Remover'),
        ),
      ],
    ),
  );
  if (ok == true) ref.read(watchHistoryProvider.notifier).dismiss(key);
}

Future<void> _resumeMovie(
  BuildContext context,
  WidgetRef ref,
  ContinueMovie item,
) async {
  final c = ProviderScope.containerOf(context);
  final src = await preferredSource(c, item.movie.key, item.movie.sources);
  if (!context.mounted) return;
  await ref.read(playVodProvider)(
    context,
    moviePlayable(item.movie, src, startAt: item.entry.position),
  );
}

Future<void> _resumeSeries(
  BuildContext context,
  WidgetRef ref,
  ContinueSeries item,
) async {
  final c = ProviderScope.containerOf(context);
  final src = await preferredSource(c, item.series.key, item.episode.sources);
  if (!context.mounted) return;
  await ref.read(playVodProvider)(
    context,
    episodePlayable(
      c,
      item.series,
      item.episode,
      src,
      startAt: item.resume?.position ?? Duration.zero,
    ),
  );
}
