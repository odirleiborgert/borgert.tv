/// Filmes e séries favoritos (chaves), mais recente primeiro.
class Favorites {
  const Favorites(this.keys);
  static const empty = Favorites([]);

  final List<String> keys;

  bool contains(String key) => keys.contains(key);

  Favorites toggle(String key) => contains(key)
      ? Favorites([
          for (final k in keys)
            if (k != key) k,
        ])
      : Favorites([key, ...keys]);

  List<String> toJson() => keys;

  factory Favorites.fromJson(Object? j) =>
      Favorites([for (final k in j as List? ?? const []) k as String]);
}
