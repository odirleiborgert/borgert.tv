import 'package:bbox/core/channel.dart';
import 'package:bbox/core/parental.dart';
import 'package:bbox/core/vod/vod_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

Channel ch(String name, String group) =>
    Channel(number: 0, name: name, url: 'http://$name', group: group);

void main() {
  test('adulto reconhece palavras inteiras', () {
    for (final g in [
      'Adultos',
      'XXX 24h',
      'Filmes Hot',
      '+18 Filmes',
      'Canais 18+',
      'ADULT',
      'Eróticos',
    ]) {
      expect(isAdultGroup(g), isTrue, reason: g);
    }
    for (final g in ['Hotelaria', 'Filmes', 'Sexta', 'Ação', '2018']) {
      expect(isAdultGroup(g), isFalse, reason: g);
    }
  });

  test('infantil reconhece', () {
    for (final g in ['Infantil', 'Desenhos', 'Kids', 'Animação', 'Infantis']) {
      expect(isKidsGroup(g), isTrue, reason: g);
    }
    expect(isKidsGroup('Ação'), isFalse);
    expect(isKidsGroup('Filmes'), isFalse);
  });

  test('canal infantil pelo nome', () {
    expect(isKidsChannel(ch('Gloob HD', 'Variedades')), isTrue);
    expect(isKidsChannel(ch('Cartoon Network', 'Variedades')), isTrue);
    expect(isKidsChannel(ch('ESPN', 'Esportes')), isFalse);
    expect(isKidsChannel(ch('Qualquer', 'Infantil')), isTrue);
  });

  test('filterChannels nas três regras', () {
    final all = [
      ch('ESPN', 'Esportes'),
      ch('Hot 1', 'Adultos'),
      ch('Gloob', 'Infantil'),
      ch('Disney XXX', 'XXX'),
    ];
    expect(identical(filterChannels(all, ContentRule.all), all), isTrue);
    expect(filterChannels(all, ContentRule.noAdult).map((c) => c.name), [
      'ESPN',
      'Gloob',
    ]);
    expect(filterChannels(all, ContentRule.kidsOnly).map((c) => c.name), [
      'Gloob',
    ]);
  });

  test('filterCatalog filtra filmes, séries e grupos', () {
    final c = buildCatalog([
      ch('Matrix (1999)', 'Ação'),
      ch('Proibido (2000)', 'Adultos'),
      ch('Frozen (2013)', 'Infantil'),
      ch('Dark S01E01', 'Séries'),
      ch('Bluey S01E01', 'Desenhos'),
    ]);
    expect(identical(filterCatalog(c, ContentRule.all), c), isTrue);
    final noAdult = filterCatalog(c, ContentRule.noAdult);
    expect(noAdult.movies.map((m) => m.name), ['Matrix', 'Frozen']);
    expect(noAdult.movieGroups, ['Ação', 'Infantil']);
    expect(noAdult.movieByKey('proibido|2000'), isNull);
    final kids = filterCatalog(c, ContentRule.kidsOnly);
    expect(kids.movies.map((m) => m.name), ['Frozen']);
    expect(kids.series.map((s) => s.name), ['Bluey']);
    expect(kids.seriesGroups, ['Desenhos']);
  });

  test('senha', () {
    expect(isValidPin('1234'), isTrue);
    for (final p in ['123', '12a4', '12345', '', ' 123']) {
      expect(isValidPin(p), isFalse, reason: p);
    }
    expect(ParentalSettings.off.enabled, isFalse);
    final s = ParentalSettings.off.withPin('4321');
    expect(s.enabled, isTrue);
    expect(s.check('4321'), isTrue);
    expect(s.check('1234'), isFalse);
    expect(ParentalSettings.off.check('4321'), isFalse);
    expect(s.pinHash, isNot(contains('4321')));
    expect(hashPin('4321'), s.pinHash);
    expect(hashPin('1234'), isNot(hashPin('4321')));
    final back = ParentalSettings.fromJson(s.toJson());
    expect(back.check('4321'), isTrue);
    expect(ParentalSettings.fromJson(const {}).enabled, isFalse);
  });

  test('desempenho: 200 000 canais em 40 grupos filtram rápido', () {
    final all = [
      for (var i = 0; i < 200000; i++)
        Channel(
          number: i,
          name: 'Canal Número $i',
          url: 'u$i',
          group: i % 40 == 0 ? 'Adultos ${i % 7}' : 'Categoria Ação ${i % 39}',
        ),
    ];
    final sw = Stopwatch()..start();
    final out = filterChannels(all, ContentRule.noAdult);
    filterChannels(all, ContentRule.kidsOnly);
    sw.stop();
    expect(out.length, 195000);
    expect(sw.elapsedMilliseconds, lessThan(150));
  });
}
