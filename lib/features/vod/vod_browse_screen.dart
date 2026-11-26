import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/vod_providers.dart';
import '../../app/watch_providers.dart';
import '../../core/vod/watch_history.dart';
import '../player/playable.dart';
import '../../core/storage.dart';
import '../../core/vod/vod_catalog.dart';
import '../../widgets/back_on_esc.dart';
import '../../widgets/focusable_tile.dart';
import '../onboarding/welcome_screen.dart';
import 'details_screen.dart';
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
  final _search = TextEditingController();
  String _query = '';

  bool get _movies => widget.section == VodSection.movies;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
          child: Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
              SingleActivator(LogicalKeyboardKey.arrowUp):
                  PreviousFocusIntent(),
            },
            child: TextField(
              controller: _search,
              autofocus: true,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: _movies ? 'Buscar filmes' : 'Buscar séries',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
        ),
        Expanded(
          child: empty
              ? Center(
                  child: Text(
                    _movies
                        ? 'Nenhum filme nesta lista.'
                        : 'Nenhuma série nesta lista.',
                  ),
                )
              : _query.trim().isEmpty
              ? _rows(c)
              : _results(c),
        ),
      ],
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
            children: [
              for (final item in cont)
                PosterCard.movie(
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
            children: [
              for (final item in cont)
                PosterCard.series(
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
    final top = _topRows();
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: top.length + groups.length,
      itemBuilder: (context, index) {
        if (index < top.length) return top[index];
        final i = index - top.length;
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
      },
    );
  }

  Widget _results(VodCatalog c) {
    final cards = _movies
        ? [for (final m in c.searchMovies(_query)) _movieCard(m)]
        : [for (final s in c.searchSeries(_query)) _seriesCard(s)];
    if (cards.isEmpty) {
      return const Center(
        child: Text('Nada com esse nome. Tente uma parte do nome.'),
      );
    }
    return _Grid(children: cards);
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
  const _Row({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 6),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      SizedBox(
        height: kPosterHeight + 48,
        child: FocusTraversalGroup(
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: children,
          ),
        ),
      ),
    ],
  );
}

class _Grid extends StatelessWidget {
  const _Grid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => GridView.builder(
    padding: const EdgeInsets.all(20),
    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: kPosterWidth + 10,
      mainAxisExtent: kPosterHeight + 48,
    ),
    itemCount: children.length,
    itemBuilder: (_, i) => children[i],
  );
}

class _SeeAll extends StatelessWidget {
  const _SeeAll({required this.onSelect});
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: kPosterWidth,
    child: FocusableTile(
      onSelect: onSelect,
      child: const SizedBox(
        height: kPosterHeight,
        child: Center(child: Text('Ver todos')),
      ),
    ),
  );
}

class _GroupScreen extends StatelessWidget {
  const _GroupScreen({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => BackOnEsc(
    child: Scaffold(
      appBar: AppBar(title: Text(title), backgroundColor: Colors.transparent),
      body: _Grid(children: children),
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
        const Icon(Icons.movie_outlined, size: 48, color: Colors.white38),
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
