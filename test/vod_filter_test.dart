import 'package:bbox/core/vod/vod_filter.dart';
import 'package:flutter_test/flutter_test.dart';

const items = [
  FilterFacts(
    name: 'Zorro',
    group: 'Ação',
    year: 1998,
    genres: ['Ação'],
    rating: 6.5,
  ),
  FilterFacts(
    name: 'Avatar',
    group: 'Ficção',
    year: 2009,
    genres: ['Ficção científica', 'Ação'],
    rating: 7.6,
  ),
  FilterFacts(
    name: 'Coco',
    group: 'Infantil',
    year: 2017,
    genres: ['Animação'],
    rating: 8.2,
  ),
  FilterFacts(name: 'Bambi', group: 'Infantil', year: 1942),
  FilterFacts(
    name: 'Duna',
    group: 'Ficção',
    year: 2021,
    genres: ['Ficção científica'],
    rating: 7.8,
  ),
];

List<String> names(VodFilter f) => [
  for (final i in applyVodFilter(items, (x) => x, f)) i.name,
];

void main() {
  test('ordens', () {
    expect(names(const VodFilter()), [
      'Avatar',
      'Bambi',
      'Coco',
      'Duna',
      'Zorro',
    ]);
    expect(names(const VodFilter(sort: VodSort.newest)), [
      'Duna',
      'Coco',
      'Avatar',
      'Zorro',
      'Bambi',
    ]);
    // Sem nota vai para o fim.
    expect(names(const VodFilter(sort: VodSort.rating)), [
      'Coco',
      'Duna',
      'Avatar',
      'Zorro',
      'Bambi',
    ]);
  });

  test('filtros', () {
    expect(names(const VodFilter(group: 'Infantil')), ['Bambi', 'Coco']);
    expect(names(const VodFilter(genre: 'Ação')), ['Avatar', 'Zorro']);
    expect(names(const VodFilter(decade: 2000)), ['Avatar']);
    expect(names(const VodFilter(decade: 0)), ['Bambi']);
    expect(names(const VodFilter(minRating: 7.7)), ['Coco', 'Duna']);
    expect(names(const VodFilter(genre: 'Ficção científica', decade: 2020)), [
      'Duna',
    ]);
  });

  test('copyWith limpa com função que devolve null', () {
    const f = VodFilter(group: 'X', genre: 'Y');
    final g = f.copyWith(group: () => null);
    expect(g.group, isNull);
    expect(g.genre, 'Y');
    expect(g.needsTmdb, isTrue);
    expect(const VodFilter().isEmpty, isTrue);
  });

  test('gêneros presentes em ordem', () {
    expect(genresOf(items), ['Ação', 'Animação', 'Ficção científica']);
  });
}
