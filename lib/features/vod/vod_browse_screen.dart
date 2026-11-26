import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/hero_provider.dart';
import '../../app/shell_providers.dart';
import '../../app/ui_scale.dart';
import '../../app/vod_providers.dart';
import '../../app/watch_providers.dart';
import '../../core/vod/watch_history.dart';
import '../player/playable.dart';
import '../../core/storage.dart';
import '../../core/vod/vod_catalog.dart';
import '../../widgets/back_on_esc.dart';
import '../../widgets/focus_first.dart';
import '../../widgets/focusable_tile.dart';
import '../onboarding/welcome_screen.dart';
import 'details_screen.dart';
import 'hero_banner.dart';
import 'play.dart';
import 'poster_card.dart';

enum VodSection { movies, series }

const _rowLimit = 30;

void openMovie(BuildContext context, VodMovie m) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => MovieDetailsScreen(movie: m)));

void openSeries(BuildContext context, VodSeries s) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => SeriesDetailsScreen(series: s)));

/// Aba Filmes ou Séries: busca + uma fileira de capas por grupo.
class VodBrowseScreen extends ConsumerStatefulWidget {
  const VodBrowseScreen({super.key, required this.section});
  final VodSection section;

  @override
  ConsumerState<VodBrowseScreen> createState() => _VodBrowseScreenState();
}

class _VodBrowseScreenState extends ConsumerState<VodBrowseScreen> {
  bool get _movies => widget.section == VodSection.movies;

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(vodCatalogProvider);
    return switch (catalog) {
      AsyncData(value: null) => const _NoVodList(),
      AsyncData(value: final c?) => _content(c),
      AsyncError() => const Center(
        child: Text('Não consegui ler a lista de filmes e séries'),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  Widget _content(VodCatalog c) {
    final empty = _movies ? c.movies.isEmpty : c.series.isEmpty;
    if (empty) {
      return Center(
        child: Text(
          _movies ? 'Nenhum filme nesta lista.' : 'Nenhuma série nesta lista.',
        ),
      );
    }
    return NotificationListener<ScrollUpdateNotification>(
      // Barra de abas ganha fundo quando o conteúdo rola.
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical) {
          ref.read(topBarSolidProvider.notifier).set(n.metrics.pixels > 40);
        }
        return false;
      },
      child: _rows(c),
    );
  }

  /// Remover do Continuar: confirma e dispensa.
  Future<void> _confirmRemove(String key) async {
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

  Future<void> _resumeMovie(ContinueMovie item) async {
    final c = ProviderScope.containerOf(context);
    final src = await preferredSource(c, item.movie.key, item.movie.sources);
    if (!mounted) return;
    await ref.read(playVodProvider)(
      context,
      moviePlayable(item.movie, src, startAt: item.entry.position),
    );
  }

  Future<void> _resumeSeries(ContinueSeries item) async {
    final c = ProviderScope.containerOf(context);
    final src = await preferredSource(c, item.series.key, item.episode.sources);
    if (!mounted) return;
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

  /// Continuar assistindo + Favoritos (só aparecem se houver itens).
  List<Widget> _topRows() {
    final rows = <Widget>[];
    if (_movies) {
      final cont = ref.watch(continueMoviesProvider).value ?? const [];
      final favs = ref.watch(favoriteMoviesProvider).value ?? const [];
      if (cont.isNotEmpty) {
        rows.add(
          _Row(
            title: 'Continuar assistindo',
            wide: true,
            children: [
              for (final item in cont)
                PosterCard.movie(
                  wide: true,
                  key: ValueKey('c:${item.movie.key}'),
                  movie: item.movie,
                  progress: item.entry.fraction,
                  onSelect: () => _resumeMovie(item),
                  onRemove: () => _confirmRemove(item.movie.key),
                ),
            ],
          ),
        );
      }
      if (favs.isNotEmpty) {
        rows.add(
          _Row(
            title: 'Favoritos',
            children: [
              for (final m in favs)
                PosterCard.movie(
                  key: ValueKey('f:${m.key}'),
                  movie: m,
                  onSelect: () => openMovie(context, m),
                ),
            ],
          ),
        );
      }
    } else {
      final cont = ref.watch(continueSeriesProvider).value ?? const [];
      final favs = ref.watch(favoriteSeriesProvider).value ?? const [];
      if (cont.isNotEmpty) {
        rows.add(
          _Row(
            title: 'Continuar assistindo',
            wide: true,
            children: [
              for (final item in cont)
                PosterCard.series(
                  wide: true,
                  key: ValueKey('c:${item.series.key}'),
                  series: item.series,
                  progress: item.resume?.fraction,
                  caption: episodeLabel(item.episode),
                  onSelect: () => _resumeSeries(item),
                  onRemove: () => _confirmRemove(item.series.key),
                ),
            ],
          ),
        );
      }
      if (favs.isNotEmpty) {
        rows.add(
          _Row(
            title: 'Favoritos',
            children: [
              for (final s in favs)
                PosterCard.series(
                  key: ValueKey('f:${s.key}'),
                  series: s,
                  onSelect: () => openSeries(context, s),
                ),
            ],
          ),
        );
      }
    }
    return rows;
  }

  Widget _rows(VodCatalog c) {
    final groups = _movies ? c.movieGroups : c.seriesGroups;
    final heroAsync = ref.watch(heroProvider(widget.section));
    final pick = heroAsync.value;
    final top = [
      if (pick != null)
        HeroBanner(key: ValueKey('hero:${pick.key}'), pick: pick)
      else if (heroAsync.isLoading)
        SizedBox(height: heroHeight(context)), // espaço do destaque
      ..._topRows(),
    ];
    final hasHero = pick != null || heroAsync.isLoading;
    return ListView.builder(
      padding: EdgeInsets.only(
        top: hasHero ? 0 : kTopBarHeight * UiScale.of(context).factor,
        bottom: 24,
      ),
      itemCount: top.length + groups.length,
      itemBuilder: (context, index) {
        if (pick == null && index == (hasHero ? 1 : 0)) {
          // Sem destaque: foco inicial na primeira capa.
          return FocusFirst(
            // Destaque carregando: espera um pouco para ele pegar o foco.
            delay: hasHero ? const Duration(milliseconds: 1500) : null,
            child: index < top.length
                ? top[index]
                : _groupRow(c, groups, index - top.length),
          );
        }
        if (index < top.length) return top[index];
        return _groupRow(c, groups, index - top.length);
      },
    );
  }

  /// Fileira de um grupo (até 30 capas + "Ver todos").
  Widget _groupRow(VodCatalog c, List<String> groups, int i) {
    final g = groups[i];
    final cards = _movies
        ? [for (final m in c.moviesIn(g)) _movieCard(m)]
        : [for (final s in c.seriesIn(g)) _seriesCard(s)];
    return _Row(
      title: g,
      children: [
        ...cards.take(_rowLimit),
        if (cards.length > _rowLimit)
          _SeeAll(
            onSelect: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _GroupScreen(title: g, children: cards),
              ),
            ),
          ),
      ],
    );
  }

  Widget _movieCard(VodMovie m) => PosterCard.movie(
    key: ValueKey(m.key),
    movie: m,
    onSelect: () => openMovie(context, m),
  );

  Widget _seriesCard(VodSeries s) => PosterCard.series(
    key: ValueKey(s.key),
    series: s,
    onSelect: () => openSeries(context, s),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.children, this.wide = false});
  final String title;
  final List<Widget> children;

  /// Cartões 16:9 (Continuar assistindo).
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final scale = UiScale.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(scale(40), scale(14), scale(40), 0),
          child: Text(
            title,
            style: TextStyle(fontSize: scale(19), fontWeight: FontWeight.w800),
          ),
        ),
        SizedBox(
          height: posterRowHeight(context, wide: wide),
          child: FocusTraversalGroup(
            child: ListView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: EdgeInsets.symmetric(horizontal: scale(34)),
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}

class _SeeAll extends StatelessWidget {
  const _SeeAll({required this.onSelect});
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final f = UiScale.of(context).factor;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 6 * f, vertical: 12),
      child: FocusableTile(
        onSelect: onSelect,
        focusScale: 1.08,
        radius: BorderRadius.circular(Brand.radius),
        child: Container(
          width: kPosterWidth * f,
          height: kPosterHeight * f,
          decoration: BoxDecoration(
            color: Brand.surface,
            borderRadius: BorderRadius.circular(Brand.radius),
          ),
          child: const Center(
            child: Text(
              'Ver todos',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }
}

class _GroupScreen extends StatelessWidget {
  const _GroupScreen({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => BackOnEsc(
    child: Scaffold(
      appBar: AppBar(title: Text(title), backgroundColor: Colors.transparent),
      body: PosterGrid(children: children),
    ),
  );
}

class _NoVodList extends StatelessWidget {
  const _NoVodList();

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.movie_outlined, size: 48, color: Brand.textDisabled),
        const SizedBox(height: 12),
        const Text('Adicione uma lista de filmes e séries'),
        const SizedBox(height: 16),
        FilledButton(
          autofocus: true,
          onPressed: () => openAddPlaylist(context, PlaylistKind.vod),
          child: const Text('Adicionar lista de filmes e séries'),
        ),
      ],
    ),
  );
}
