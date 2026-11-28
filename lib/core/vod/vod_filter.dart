import 'title_parser.dart';

/// Ordem da tela Explorar.
enum VodSort { az, newest, rating }

const kSortLabels = {
  VodSort.az: 'A–Z',
  VodSort.newest: 'Mais novos',
  VodSort.rating: 'Mais bem avaliados',
};

/// Décadas oferecidas (0 = antes de 1990).
const kDecades = [2020, 2010, 2000, 1990, 0];

String decadeLabel(int d) => d == 0 ? 'Antes de 1990' : 'Anos $d';

const kMinRatings = [6.0, 7.0, 8.0];

/// O que a tela Explorar precisa saber de um filme ou série.
class FilterFacts {
  const FilterFacts({
    required this.name,
    required this.group,
    this.year,
    this.genres = const [],
    this.rating,
  });
  final String name;
  final String group;
  final int? year;

  /// Do TMDB (vazio se ainda não houver dados).
  final List<String> genres;
  final double? rating;
}

class VodFilter {
  const VodFilter({
    this.sort = VodSort.az,
    this.group,
    this.genre,
    this.decade,
    this.minRating,
  });
  final VodSort sort;
  final String? group;
  final String? genre;
  final int? decade;
  final double? minRating;

  bool get isEmpty =>
      group == null && genre == null && decade == null && minRating == null;

  /// Gênero e nota dependem do TMDB.
  bool get needsTmdb => genre != null || minRating != null;

  VodFilter copyWith({
    VodSort? sort,
    String? Function()? group,
    String? Function()? genre,
    int? Function()? decade,
    double? Function()? minRating,
  }) => VodFilter(
    sort: sort ?? this.sort,
    group: group == null ? this.group : group(),
    genre: genre == null ? this.genre : genre(),
    decade: decade == null ? this.decade : decade(),
    minRating: minRating == null ? this.minRating : minRating(),
  );

  bool matches(FilterFacts f) {
    if (group != null && f.group != group) return false;
    if (genre != null && !f.genres.contains(genre)) return false;
    if (minRating != null && (f.rating ?? 0) < minRating!) return false;
    if (decade case final d?) {
      final y = f.year;
      if (y == null) return false;
      if (d == 0 ? y >= 1990 : (y < d || y >= d + 10)) return false;
    }
    return true;
  }
}

/// Filtra e ordena. Empates (e sem ano/nota) ficam em ordem alfabética,
/// os sem ano/nota no fim.
List<T> applyVodFilter<T>(
  List<T> items,
  FilterFacts Function(T) facts,
  VodFilter filter,
) {
  final rows = [
    for (final i in items)
      if (facts(i) case final f when filter.matches(f))
        (i, f, normalizeKey(f.name)),
  ];
  int byName((T, FilterFacts, String) a, (T, FilterFacts, String) b) =>
      a.$3.compareTo(b.$3);
  int desc(num? a, num? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return b.compareTo(a);
  }

  rows.sort(
    (a, b) => switch (filter.sort) {
      VodSort.az => byName(a, b),
      VodSort.newest => _or(desc(a.$2.year, b.$2.year), () => byName(a, b)),
      VodSort.rating => _or(desc(a.$2.rating, b.$2.rating), () => byName(a, b)),
    },
  );
  return [for (final r in rows) r.$1];
}

int _or(int first, int Function() then) => first != 0 ? first : then();

/// Gêneros presentes, em ordem alfabética.
List<String> genresOf(Iterable<FilterFacts> all) {
  final set = <String>{for (final f in all) ...f.genres};
  return set.toList()
    ..sort((a, b) => normalizeKey(a).compareTo(normalizeKey(b)));
}
