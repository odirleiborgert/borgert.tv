import 'dart:io';

import 'package:bbox/core/channel.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/vod/favorites.dart';
import 'package:bbox/core/vod/vod_catalog.dart';
import 'package:bbox/core/vod/watch_history.dart';
import 'package:flutter_test/flutter_test.dart';

const min = Duration(minutes: 1);
final t0 = DateTime(2026, 11, 26, 20);

WatchEntry e(
  String key,
  int posMin,
  int durMin, {
  int at = 0,
  String? series,
}) => WatchEntry(
  key: key,
  position: min * posMin,
  duration: min * durMin,
  updatedAt: t0.add(min * at),
  url: 'http://v/$key',
  seriesKey: series,
);

Channel ch(int n, String name) =>
    Channel(number: n, name: name, url: 'http://v/$n', group: 'G');

final catalog = buildCatalog([
  ch(1, 'Matrix (1999)'),
  ch(2, 'Sintel (2010)'),
  ch(3, 'Dark S01E01'),
  ch(4, 'Dark S01E03'),
  ch(5, 'Dark S02E01'),
  ch(6, 'Lost S01E01'),
]);
VodSeries get dark => catalog.series.firstWhere((s) => s.name == 'Dark');
VodEpisode ep(VodSeries s, int season, int n) =>
    s.seasons[season]!.firstWhere((x) => x.episode == n);

void main() {
  test('regra de visto', () {
    expect(isWatched(min * 90, min * 100), isTrue);
    expect(isWatched(min * 89, min * 100), isFalse);
    expect(
      isWatched(const Duration(minutes: 18, seconds: 30), min * 20),
      isTrue,
      reason: 'faltando < 2 min',
    );
    expect(isWatched(min * 5, Duration.zero), isFalse);
  });

  test('próximo episódio pula buracos e vira de temporada', () {
    expect(nextEpisodeAfter(dark, ep(dark, 1, 1))!.episode, 3);
    final n = nextEpisodeAfter(dark, ep(dark, 1, 3))!;
    expect((n.season, n.episode), (2, 1));
    expect(nextEpisodeAfter(dark, ep(dark, 2, 1)), isNull);
  });

  test('série: em andamento continua no mesmo; visto vai ao próximo; último visto sai', () {
    final k = ep(dark, 1, 1).key;
    var h = WatchHistory.empty.record(e(k, 10, 50, series: dark.key));
    var t = seriesTarget(dark, h)!;
    expect(t.episode.key, k);
    expect(t.resume!.position, min * 10);

    h = h.record(e(k, 49, 50, at: 1, series: dark.key));
    t = seriesTarget(dark, h)!;
    expect(t.episode.episode, 3);
    expect(t.resume, isNull);

    h = h.record(e(ep(dark, 2, 1).key, 50, 50, at: 2, series: dark.key));
    expect(seriesTarget(dark, h), isNull);
  });

  test(
    'continuar filmes: < 30 s e visto ficam fora; mais recente primeiro',
    () {
      final matrix = catalog.movies.firstWhere((m) => m.name == 'Matrix');
      final sintel = catalog.movies.firstWhere((m) => m.name == 'Sintel');
      var h = WatchHistory.empty
          .record(e(matrix.key, 10, 100, at: 1))
          .record(e(sintel.key, 3, 14, at: 2));
      expect(continueMovies(catalog, h).map((c) => c.movie.name), [
        'Sintel',
        'Matrix',
      ]);
      h = h.record(
        WatchEntry(
          key: sintel.key,
          position: const Duration(seconds: 20),
          duration: min * 14,
          updatedAt: t0.add(min * 3),
          url: 'u',
        ),
      );
      expect(continueMovies(catalog, h).map((c) => c.movie.name), ['Matrix']);
      h = h.record(e(matrix.key, 99, 100, at: 4));
      expect(continueMovies(catalog, h), isEmpty);
      h = h.record(e(matrix.key, 5, 100, at: 5));
      expect(
        continueMovies(catalog, h).single.movie.name,
        'Matrix',
        reason: 'revisto do início volta',
      );
    },
  );

  test('dispensado sai até haver novo registro', () {
    final matrix = catalog.movies.firstWhere((m) => m.name == 'Matrix');
    var h = WatchHistory.empty
        .record(e(matrix.key, 10, 100, at: 1))
        .dismiss(matrix.key, t0.add(min * 2));
    expect(continueMovies(catalog, h), isEmpty);
    h = h.record(e(matrix.key, 12, 100, at: 3));
    expect(continueMovies(catalog, h), isNotEmpty);
    h = h
        .dismiss(dark.key, t0.add(min * 10))
        .record(e(ep(dark, 1, 1).key, 10, 50, at: 4, series: dark.key));
    expect(continueSeries(catalog, h), isEmpty);
  });

  test('título fora do catálogo não aparece, mas o registro fica', () {
    final h = WatchHistory.empty.record(e('sumiu|2001', 10, 100));
    expect(continueMovies(catalog, h), isEmpty);
    expect(h['sumiu|2001'], isNotNull);
  });

  test('continuar séries aponta para o episódio certo', () {
    final h = WatchHistory.empty
        .record(e(ep(dark, 1, 1).key, 50, 50, at: 1, series: dark.key))
        .record(
          e(
            catalog.series
                .firstWhere((s) => s.name == 'Lost')
                .seasons[1]!
                .first
                .key,
            5,
            40,
            at: 2,
            series: 'lost',
          ),
        );
    final items = continueSeries(catalog, h);
    expect(items.map((c) => c.series.name), ['Lost', 'Dark']);
    expect(items.last.episode.episode, 3);
  });

  test('favoritos: toggle e mais recente primeiro', () {
    var f = Favorites.empty.toggle('a').toggle('b');
    expect(f.keys, ['b', 'a']);
    expect(f.contains('a'), isTrue);
    f = f.toggle('a');
    expect(f.keys, ['b']);
    expect(Favorites.fromJson(f.toJson()).keys, ['b']);
  });

  test('JSON e Storage ida e volta', () async {
    final dir = Directory.systemTemp.createTempSync('wh');
    addTearDown(() => dir.deleteSync(recursive: true));
    final s = Storage(dir);
    final h = WatchHistory.empty
        .record(e('m|1999', 10, 100, series: null))
        .dismiss('x', t0);
    await s.saveWatchHistory(h);
    await s.saveFavorites(Favorites.empty.toggle('m|1999'));
    final s2 = Storage(dir);
    final back = await s2.loadWatchHistory();
    expect(back['m|1999']!.position, min * 10);
    expect(back['m|1999']!.url, 'http://v/m|1999');
    expect(back.dismissed['x'], t0);
    expect((await s2.loadFavorites()).keys, ['m|1999']);
    await s2.clear();
    expect((await s2.loadWatchHistory()).entries, isEmpty);
  });

  test('série: < 30 s em tudo fica fora; terminou E01 e abriu E03 por 10 s fica, sem posição', () {
    final k1 = ep(dark, 1, 1).key, k3 = ep(dark, 1, 3).key;
    var h = WatchHistory.empty.record(
      WatchEntry(
        key: k1,
        position: const Duration(seconds: 10),
        duration: min * 50,
        updatedAt: t0,
        url: 'u',
        seriesKey: dark.key,
      ),
    );
    expect(continueSeries(catalog, h), isEmpty);
    h = h
        .record(e(k1, 50, 50, at: 1, series: dark.key))
        .record(
          WatchEntry(
            key: k3,
            position: const Duration(seconds: 10),
            duration: min * 50,
            updatedAt: t0.add(min * 2),
            url: 'u',
            seriesKey: dark.key,
          ),
        );
    final c = continueSeries(catalog, h).single;
    expect(c.episode.episode, 3);
    expect(c.resume, isNull);
  });
}
