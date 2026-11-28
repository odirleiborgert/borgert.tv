import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/vod_providers.dart';
import '../../core/vod/tmdb.dart';
import '../../core/vod/vod_catalog.dart';
import '../../core/vod/vod_filter.dart';
import '../../widgets/back_on_esc.dart';
import '../../widgets/focusable_tile.dart';
import 'poster_card.dart';
import 'vod_browse_screen.dart';

void openExplore(BuildContext context, VodSection section) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ExploreScreen(section: section)),
    );

/// Todos os filmes (ou séries) em grade, com ordem e filtros.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key, required this.section});
  final VodSection section;

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  VodFilter _filter = const VodFilter();

  /// Dados do TMDB já guardados (lidos uma vez ao abrir).
  final Map<String, TmdbInfo?> _info = {};
  TmdbRepository? _repo;
  bool _repoReady = false;

  bool get _movies => widget.section == VodSection.movies;

  @override
  void initState() {
    super.initState();
    ref
        .read(tmdbRepositoryProvider.future)
        .then((r) async {
          await r.ready();
          if (mounted) {
            setState(() {
              _repo = r;
              _repoReady = true;
            });
          }
        })
        .catchError((Object _) {
          if (mounted) setState(() => _repoReady = true);
        });
  }

  TmdbInfo? _cached(String key, TmdbInfo? Function(TmdbRepository) read) {
    final repo = _repo;
    if (repo == null) return null;
    return _info.putIfAbsent(key, () => read(repo));
  }

  FilterFacts _movieFacts(VodMovie m) {
    final i = _cached('m:${m.key}', (r) => r.cachedMovie(m));
    return FilterFacts(
      name: m.name,
      group: m.group,
      year: m.year ?? i?.year,
      genres: i?.genres ?? const [],
      rating: i?.rating,
    );
  }

  FilterFacts _seriesFacts(VodSeries s) {
    final i = _cached('s:${s.key}', (r) => r.cachedSeries(s));
    return FilterFacts(
      name: s.name,
      group: s.group,
      year: s.year ?? i?.year,
      genres: i?.genres ?? const [],
      rating: i?.rating,
    );
  }

  Future<T?> _pick<T>(String title, Map<T?, String> options, T? current) async {
    final entries = options.entries.toList();
    final at = entries.indexWhere((e) => e.key == current);
    final picked = await showDialog<(T?,)>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          for (var i = 0; i < entries.length; i++)
            SimpleDialogOption(
              child: FocusableTile(
                autofocus: i == (at < 0 ? 0 : at),
                selected: i == at,
                onSelect: () => Navigator.pop(ctx, (entries[i].key,)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Text(entries[i].value),
                ),
              ),
            ),
        ],
      ),
    );
    if (picked == null) throw const _Cancelled();
    return picked.$1;
  }

  /// Abre a escolha e aplica; Voltar no diálogo não muda nada.
  Future<void> _choose<T>(
    String title,
    Map<T?, String> options,
    T? current,
    VodFilter Function(T? v) apply,
  ) async {
    try {
      final v = await _pick(title, options, current);
      if (mounted) setState(() => _filter = apply(v));
    } on _Cancelled {
      // nada
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(vodCatalogProvider).value;
    final title = _movies ? 'Explorar filmes' : 'Explorar séries';
    if (catalog == null || !_repoReady) {
      return BackOnEsc(
        child: Scaffold(
          appBar: AppBar(title: Text(title)),
          body: const Center(child: CircularProgressIndicator()),
        ),
      );
    }
    final List<Widget> cards;
    final List<FilterFacts> allFacts;
    final List<String> groups;
    if (_movies) {
      allFacts = [for (final m in catalog.movies) _movieFacts(m)];
      groups = catalog.movieGroups;
      cards = [
        for (final m in applyVodFilter(catalog.movies, _movieFacts, _filter))
          PosterCard.movie(
            key: ValueKey(m.key),
            movie: m,
            onSelect: () => openMovie(context, m),
          ),
      ];
    } else {
      allFacts = [for (final s in catalog.series) _seriesFacts(s)];
      groups = catalog.seriesGroups;
      cards = [
        for (final s in applyVodFilter(catalog.series, _seriesFacts, _filter))
          PosterCard.series(
            key: ValueKey(s.key),
            series: s,
            onSelect: () => openSeries(context, s),
          ),
      ];
    }
    final genres = genresOf(allFacts);
    final noun = _movies
        ? (cards.length == 1 ? 'filme' : 'filmes')
        : (cards.length == 1 ? 'série' : 'séries');
    final f = _filter;

    return BackOnEsc(
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FocusTraversalGroup(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _FilterChip(
                      autofocus: true,
                      label: 'Ordem: ${kSortLabels[f.sort]}',
                      onSelect: () => _choose<VodSort>(
                        'Ordem',
                        {for (final e in kSortLabels.entries) e.key: e.value},
                        f.sort,
                        (v) => f.copyWith(sort: v ?? VodSort.az),
                      ),
                    ),
                    _FilterChip(
                      label: 'Categoria: ${f.group ?? 'Todas'}',
                      active: f.group != null,
                      onSelect: () => _choose<String>(
                        'Categoria',
                        {null: 'Todas', for (final g in groups) g: g},
                        f.group,
                        (v) => f.copyWith(group: () => v),
                      ),
                    ),
                    if (genres.isNotEmpty || f.genre != null)
                      _FilterChip(
                        label: 'Gênero: ${f.genre ?? 'Todos'}',
                        active: f.genre != null,
                        onSelect: () => _choose<String>(
                          'Gênero',
                          {null: 'Todos', for (final g in genres) g: g},
                          f.genre,
                          (v) => f.copyWith(genre: () => v),
                        ),
                      ),
                    _FilterChip(
                      label:
                          'Ano: ${f.decade == null ? 'Todos' : decadeLabel(f.decade!)}',
                      active: f.decade != null,
                      onSelect: () => _choose<int>(
                        'Ano',
                        {
                          null: 'Todos',
                          for (final d in kDecades) d: decadeLabel(d),
                        },
                        f.decade,
                        (v) => f.copyWith(decade: () => v),
                      ),
                    ),
                    _FilterChip(
                      label:
                          'Nota: ${f.minRating == null ? 'Qualquer' : '${f.minRating!.toStringAsFixed(0)}+'}',
                      active: f.minRating != null,
                      onSelect: () => _choose<double>(
                        'Nota mínima (TMDB)',
                        {
                          null: 'Qualquer',
                          for (final r in kMinRatings)
                            r: '${r.toStringAsFixed(0)} ou mais',
                        },
                        f.minRating,
                        (v) => f.copyWith(minRating: () => v),
                      ),
                    ),
                    if (!f.isEmpty)
                      _FilterChip(
                        label: 'Limpar filtros',
                        icon: Icons.close,
                        onSelect: () =>
                            setState(() => _filter = VodFilter(sort: f.sort)),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Text(
                f.needsTmdb
                    ? '${cards.length} $noun · gênero e nota só valem para títulos que já têm dados do TMDB'
                    : '${cards.length} $noun',
                style: const TextStyle(color: Brand.textSecondary),
              ),
            ),
            Expanded(
              child: cards.isEmpty
                  ? const Center(child: Text('Nada com esses filtros.'))
                  : FocusTraversalGroup(child: PosterGrid(children: cards)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.onSelect,
    this.active = false,
    this.autofocus = false,
    this.icon = Icons.arrow_drop_down,
  });
  final String label;
  final VoidCallback onSelect;
  final bool active;
  final bool autofocus;
  final IconData icon;

  @override
  Widget build(BuildContext context) => FocusableTile(
    autofocus: autofocus,
    selected: active,
    onSelect: onSelect,
    radius: BorderRadius.circular(20),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Text(label), const SizedBox(width: 4), Icon(icon, size: 18)],
      ),
    ),
  );
}
