import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/vod_providers.dart';
import '../../widgets/back_on_esc.dart';
import 'poster_card.dart';
import 'vod_browse_screen.dart';

/// Busca de filmes ou séries (aberta pela lupa da barra de abas).
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, required this.section});

  /// Null (Início): filmes e séries juntos.
  final VodSection? section;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _search = TextEditingController();
  String _query = '';

  bool get _movies => widget.section != VodSection.series;
  bool get _series => widget.section != VodSection.movies;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(vodCatalogProvider).value;
    final cards = c == null || _query.trim().isEmpty
        ? const <Widget>[]
        : [
            if (_movies)
              for (final m in c.searchMovies(_query))
                PosterCard.movie(
                  key: ValueKey('m:${m.key}'),
                  movie: m,
                  onSelect: () => openMovie(context, m),
                ),
            if (_series)
              for (final s in c.searchSeries(_query))
                PosterCard.series(
                  key: ValueKey('s:${s.key}'),
                  series: s,
                  onSelect: () => openSeries(context, s),
                ),
          ];

    return BackOnEsc(
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Row(
                  children: [
                    ExcludeFocus(
                      child: IconButton(
                        tooltip: 'Voltar',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Shortcuts(
                        shortcuts: const {
                          SingleActivator(LogicalKeyboardKey.arrowDown):
                              NextFocusIntent(),
                        },
                        child: TextField(
                          controller: _search,
                          autofocus: true,
                          onChanged: (v) => setState(() => _query = v),
                          style: const TextStyle(fontSize: 18),
                          decoration: InputDecoration(
                            hintText: switch (widget.section) {
                              VodSection.movies => 'Buscar filmes',
                              VodSection.series => 'Buscar séries',
                              null => 'Buscar filmes e séries',
                            },
                            prefixIcon: const Icon(Icons.search),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _query.trim().isEmpty
                    ? const SizedBox()
                    : cards.isEmpty
                    ? const Center(
                        child: Text(
                          'Nada com esse nome. Tente uma parte do nome.',
                        ),
                      )
                    : PosterGrid(children: cards),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
