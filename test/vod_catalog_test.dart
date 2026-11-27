import 'package:bbox/core/channel.dart';
import 'package:bbox/core/vod/vod_catalog.dart';
import 'package:bbox/core/xtream.dart';
import 'package:flutter_test/flutter_test.dart';

var _n = 0;
Channel item(String name, String group, {String? logo}) => Channel(
  number: ++_n,
  name: name,
  url: 'http://v/$_n.mp4',
  group: group,
  logo: logo,
);

void main() {
  test('versões viram um filme com várias fontes', () {
    final c = buildCatalog([
      item(
        'Sintel (2010) [Dublado]',
        'Filmes | Animação',
        logo: 'http://l/s.jpg',
      ),
      item('Sintel (2010) [Legendado]', 'Filmes | Animação'),
      item('Matrix (1999)', 'Filmes | Ação'),
    ]);
    expect(c.movies.length, 2);
    final s = c.movies.firstWhere((m) => m.name == 'Sintel');
    expect(s.year, 2010);
    expect(s.sources.map((x) => x.label), ['Dublado', 'Legendado']);
    expect(s.logo, 'http://l/s.jpg');
    expect(c.series, isEmpty);
  });

  test('mesmo endereço em duas categorias vira uma versão só', () {
    Channel at(String group) => Channel(
      number: ++_n,
      name: 'Duna (2021)',
      url: 'http://v/duna.mp4',
      group: group,
    );
    final c = buildCatalog([at('Lançamentos'), at('Ficção')]);
    expect(c.movies.single.sources.length, 1);
    expect(c.movies.single.sources.single.label, 'Original');
  });

  test('cópias sem marcador ganham nomes diferentes', () {
    final c = buildCatalog([
      item('Duna (2021)', 'Lançamentos'),
      item('Duna (2021)', 'Ficção'),
      item('Duna (2021) [Dublado]', 'Ficção'),
      item('Duna (2021) [Dublado]', 'Ficção'),
    ]);
    expect(c.movies.single.sources.map((x) => x.label), [
      'Original · Lançamentos',
      'Original · Ficção',
      'Dublado · opção 1',
      'Dublado · opção 2',
    ]);
  });

  test('episódio repetido em duas listas: nomes diferentes', () {
    final c = buildCatalog([
      item('Dark S01E01', 'Séries | Netflix'),
      item('Dark S01E01', 'Séries | Suspense'),
    ]);
    final ep = c.series.single.seasons[1]!.single;
    expect(ep.sources.map((x) => x.label), [
      'Original · Séries | Netflix',
      'Original · Séries | Suspense',
    ]);
  });

  test('episódios de grupos diferentes vão para a mesma série, ordenados', () {
    final c = buildCatalog([
      item('Dark S02E01', 'Séries | Netflix'),
      item('Dark S01E02', 'Séries | Suspense'),
      item('Dark S01E01', 'Séries | Suspense'),
      item('Dark S01E01 Legendado', 'Séries | Suspense'),
    ]);
    expect(c.series.length, 1);
    final d = c.series.single;
    expect(d.name, 'Dark');
    expect(d.group, 'Séries | Netflix', reason: 'grupo do primeiro item');
    expect(d.seasons.keys, [1, 2]);
    expect(d.seasons[1]!.map((e) => e.episode), [1, 2]);
    expect(d.seasons[1]!.first.sources.map((s) => s.label), [
      'Original',
      'Legendado',
    ]);
    expect(d.seasons[1]!.first.key, '${d.key}|S01E01');
  });

  test('grupos na ordem em que aparecem', () {
    final c = buildCatalog([
      item('A (2000)', 'Ação'),
      item('B (2001)', 'Comédia'),
      item('C (2002)', 'Ação'),
      item('Série X S01E01', 'Séries'),
    ]);
    expect(c.movieGroups, ['Ação', 'Comédia']);
    expect(c.seriesGroups, ['Séries']);
    expect(c.moviesIn('Ação').map((m) => m.name), ['A', 'C']);
  });

  test('busca sem acento e por parte do nome', () {
    final c = buildCatalog([
      item('Ação Total (1990)', 'G'),
      item('Dark S01E01', 'S'),
    ]);
    expect(c.searchMovies('acao').single.name, 'Ação Total');
    expect(c.searchMovies('TOTAL').single.name, 'Ação Total');
    expect(c.searchSeries('dar').single.name, 'Dark');
    expect(c.searchMovies(''), isEmpty);
  });

  test('desempenho: 20 000 itens em menos de 2 s', () {
    final items = [
      for (var i = 0; i < 15000; i++)
        item('Filme $i (${1950 + i % 70}) [Dublado] 1080p', 'G${i % 30}'),
      for (var i = 0; i < 5000; i++)
        item('Serie ${i % 200} S0${1 + i % 5}E${10 + i % 25}', 'S${i % 10}'),
    ];
    final sw = Stopwatch()..start();
    final c = buildCatalog(items);
    sw.stop();
    expect(c.movies.length, 15000);
    expect(c.series.length, 200);
    expect(sw.elapsedMilliseconds, lessThan(2000));
  });

  test('buildCatalogAsync dá o mesmo resultado', () async {
    final items = [for (var i = 0; i < 4000; i++) item('Filme $i (2000)', 'G')];
    final c = await buildCatalogAsync(items);
    expect(c.movies.length, 4000);
  });

  group('xtream', () {
    Channel marker(String name, String id, {String group = 'Drama'}) => Channel(
      number: 0,
      name: name,
      url: '$kXtreamSeriesScheme$id',
      group: group,
      logo: 'http://capa/$id',
    );

    test('marcador vira série sem episódios com xtreamId', () {
      final c = buildCatalog([marker('Série X', '40')]);
      expect(c.movies, isEmpty);
      final s = c.series.single;
      expect(s.name, 'Série X');
      expect(s.xtreamId, '40');
      expect(s.group, 'Drama');
      expect(s.logo, 'http://capa/40');
      expect(s.seasons, isEmpty);
      expect(c.seriesGroups, ['Drama']);
    });

    test('marcador + episódios formam uma série com temporadas', () {
      final c = buildCatalog([
        marker('Série X', '40'),
        item('Série X S01E02', ''),
        item('Série X S01E01', ''),
        item('Série X S02E01', ''),
      ]);
      final s = c.series.single;
      expect(s.xtreamId, '40');
      expect(s.group, 'Drama');
      expect(s.logo, 'http://capa/40');
      expect(s.seasons.keys, [1, 2]);
      expect(s.seasons[1]!.map((e) => e.episode), [1, 2]);
      expect(c.seriesGroups, ['Drama']);
    });

    test('episódios antes do marcador também usam grupo e capa dele', () {
      final c = buildCatalog([
        item('Série X S01E01', ''),
        marker('Série X', '40'),
      ]);
      final s = c.series.single;
      expect(s.xtreamId, '40');
      expect(s.group, 'Drama');
      expect(s.logo, 'http://capa/40');
      expect(c.seriesGroups, ['Drama']);
    });

    test('série normal não tem xtreamId', () {
      final c = buildCatalog([item('Outra S01E01', 'G')]);
      expect(c.series.single.xtreamId, isNull);
    });
  });

  test('xtream: mesma série dublada e legendada vira uma com duas versões', () {
    Channel m(String name, String id) => Channel(
      number: 0,
      name: name,
      url: '$kXtreamSeriesScheme$id',
      group: 'Drama',
    );
    final c = buildCatalog([
      m('Round 6 [Dublado]', '1'),
      m('Round 6 [Legendado]', '2'),
      item('Round 6 S01E01 [Dublado]', ''),
      item('Round 6 S01E01 [Legendado]', ''),
    ]);
    final s = c.series.single;
    expect(s.xtreamSources, {
      '1': 'Round 6 [Dublado]',
      '2': 'Round 6 [Legendado]',
    });
    expect(s.xtreamId, '1');
    expect(s.seasons[1]!.single.sources.map((x) => x.label), [
      'Dublado',
      'Legendado',
    ]);
  });
}
