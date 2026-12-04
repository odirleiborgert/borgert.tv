import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/hero_provider.dart';
import '../../app/shell_providers.dart';
import '../../app/ui_scale.dart';
import '../../app/vod_providers.dart';
import '../../app/watch_providers.dart';
import '../../core/vod/watch_history.dart';
import '../../core/storage.dart';
import '../../core/vod/vod_catalog.dart';
import '../../widgets/back_on_esc.dart';
import '../../widgets/focus_first.dart';
import '../../widgets/focusable_tile.dart';
import '../onboarding/welcome_screen.dart';
import 'details_screen.dart';
import 'hero_banner.dart';
import 'hero_carousel.dart';
import 'vod_rows.dart';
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
      AsyncData(value: null) => const NoVodList(),
      AsyncData(value: final c?) => _content(c),
      AsyncError() => const Center(
        child: Text('Não consegui ler a lista de filmes e séries'),
      ),
      _ => _loading(),
    };
  }

  /// Catálogo completo ainda montando: os destaques (da lista de destaques,
  /// que fica pronta antes) já aparecem; as fileiras entram depois, na
  /// mesma lista — o carrossel segue sem recomeçar nem perder o foco.
  Widget _loading() {
    final picks = ref.watch(heroProvider(widget.section)).value ?? const [];
    if (picks.isEmpty) return const Center(child: CircularProgressIndicator());
    return _scrolling(_rows(null));
  }

  /// Mesma chave carregando e pronto: o carrossel não recomeça nem perde o
  /// foco quando as fileiras chegam.
  Widget _carousel(List<HeroPick> picks) =>
      HeroCarousel(key: ValueKey('hero:${widget.section.name}'), picks: picks);

  Widget _content(VodCatalog c) {
    final empty = _movies ? c.movies.isEmpty : c.series.isEmpty;
    if (empty) {
      return Center(
        child: Text(
          _movies ? 'Nenhum filme nesta lista.' : 'Nenhuma série nesta lista.',
        ),
      );
    }
    return _scrolling(_rows(c));
  }

  /// Barra de abas ganha fundo quando o conteúdo rola.
  Widget _scrolling(Widget child) =>
      NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) {
          if (n.metrics.axis == Axis.vertical) {
            ref.read(topBarSolidProvider.notifier).set(n.metrics.pixels > 40);
          }
          return false;
        },
        child: child,
      );

  /// Continuar assistindo + Favoritos (só aparecem se houver itens).
  List<Widget> _topRows() {
    final List<ContinueItem> cont = _movies
        ? ref.watch(continueMoviesProvider).value ?? const []
        : ref.watch(continueSeriesProvider).value ?? const [];
    final List<Object> favs = _movies
        ? ref.watch(favoriteMoviesProvider).value ?? const []
        : ref.watch(favoriteSeriesProvider).value ?? const [];
    return [
      if (cont.isNotEmpty)
        PosterRow(
          title: 'Continuar assistindo',
          wide: true,
          children: [for (final i in cont) continueCard(context, ref, i)],
        ),
      if (favs.isNotEmpty)
        PosterRow(
          title: 'Favoritos',
          wide: true,
          children: [for (final f in favs) favoriteCard(context, f)],
        ),
    ];
  }

  /// [c] null: catálogo ainda montando (só destaques e um indicador).
  Widget _rows(VodCatalog? c) {
    final groups = c == null
        ? const <String>[]
        : _movies
        ? c.movieGroups
        : c.seriesGroups;
    final heroAsync = ref.watch(heroProvider(widget.section));
    final picks = heroAsync.value ?? const [];
    final top = [
      if (picks.isNotEmpty)
        _carousel(picks)
      else if (heroAsync.isLoading)
        SizedBox(height: heroHeight(context)), // espaço do destaque
      ..._topRows(),
      if (c == null)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
    ];
    final hasHero = picks.isNotEmpty || heroAsync.isLoading;
    return ListView.builder(
      padding: EdgeInsets.only(
        top: hasHero ? 0 : kTopBarHeight * UiScale.of(context).factor,
        bottom: 24,
      ),
      itemCount: top.length + groups.length,
      itemBuilder: (context, index) {
        if (picks.isEmpty && index == (hasHero ? 1 : 0)) {
          // Sem destaque: foco inicial na primeira capa.
          return FocusFirst(
            // Destaque carregando: espera um pouco para ele pegar o foco.
            delay: hasHero ? const Duration(milliseconds: 1500) : null,
            child: index < top.length
                ? top[index]
                : _groupRow(c!, groups, index - top.length),
          );
        }
        if (index < top.length) return top[index];
        return _groupRow(c!, groups, index - top.length);
      },
    );
  }

  /// Fileira de um grupo (até 30 capas + "Ver todos").
  Widget _groupRow(VodCatalog c, List<String> groups, int i) {
    final g = groups[i];
    // Fileira em cartões 16:9; a grade do "Ver todos" em capas verticais.
    List<Widget> cards({required bool wide}) => _movies
        ? [for (final m in c.moviesIn(g)) _movieCard(m, wide: wide)]
        : [for (final s in c.seriesIn(g)) _seriesCard(s, wide: wide)];
    final row = cards(wide: true);
    return PosterRow(
      title: g,
      wide: true,
      children: [
        ...row.take(_rowLimit),
        if (row.length > _rowLimit)
          _SeeAll(
            onSelect: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    _GroupScreen(title: g, children: cards(wide: false)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _movieCard(VodMovie m, {bool wide = false}) => PosterCard.movie(
    wide: wide,
    key: ValueKey(m.key),
    movie: m,
    onSelect: () => openMovie(context, m),
  );

  Widget _seriesCard(VodSeries s, {bool wide = false}) => PosterCard.series(
    wide: wide,
    key: ValueKey(s.key),
    series: s,
    onSelect: () => openSeries(context, s),
  );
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
          width: kWideWidth * f,
          height: kWideHeight * f,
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

class NoVodList extends StatelessWidget {
  const NoVodList({super.key});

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
