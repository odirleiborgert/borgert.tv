import 'dart:io';

import 'package:bbox/core/channel.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/vod/title_parser.dart';
import 'package:bbox/core/vod/vod_catalog.dart';
import 'package:bbox/core/xtream.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tudo o que a tela usa do catálogo, num texto comparável.
String dump(VodCatalog c) {
  String src(List<VodSource> l) =>
      [for (final s in l) '${s.url}~${s.label}~${s.logo}~${s.userAgent}']
          .join(',');
  return [
    for (final m in c.movies)
      'M ${m.key}|${m.name}|${m.year}|${m.group}|${m.logo}|${src(m.sources)}',
    for (final s in c.series) ...[
      'S ${s.key}|${s.name}|${s.year}|${s.group}|${s.logo}|${s.xtreamSources}',
      for (final e in s.seasons.entries)
        for (final ep in e.value)
          '  ${ep.season}x${ep.episode} ${src(ep.sources)}',
    ],
  ].join('\n');
}

const names = [
  'Breaking Bad S01 E03 [Dublado] 4K',
  'Breaking Bad S01E04 [Legendado]',
  'Friends.S02E01.720p',
  '(Des)encontro Perfeito (2015) [Dublado]',
  'Ação Total!! 2019 DUB HD',
  '   Nome com espaços   ',
  'Show 1x05 Dual FHD H265 HEVC',
  'Doc S00E00',
  'Sem marcador',
  'Matrix (1999) [4K] [UHD] 2160p 1080p 480p SD Nacional',
  '1917 (2019)',
  '_.:',
];

List<Channel> items() => [
  for (var i = 0; i < names.length; i++)
    Channel(
      number: i + 1,
      name: names[i],
      url: 'http://v/$i.mp4',
      group: i.isEven ? 'Filmes' : 'Séries',
      logo: i % 3 == 0 ? 'http://l/$i.jpg' : null,
      userAgent: i == 4 ? 'UA' : null,
    ),
  Channel(
    number: 99,
    name: 'Lost (2004) [Dublado]',
    url: '${kXtreamSeriesScheme}77',
    group: 'Séries',
  ),
];

void main() {
  test('título gravado: ida e volta igual a ler o nome', () {
    for (final n in [...names, 'Lost (2004) [Dublado]']) {
      final t = parseTitle(n);
      final back = decodeTitle(n, encodeTitle(n, t))!;
      expect(
        '${back.name}|${back.year}|${back.season}|${back.episode}|${back.tags}',
        '${t.name}|${t.year}|${t.season}|${t.episode}|${t.tags}',
        reason: n,
      );
    }
  });

  test('título gravado fora do formato → null', () {
    expect(decodeTitle('abc', null), isNull);
    expect(decodeTitle('abc', const []), isNull);
    expect(decodeTitle('abc', const [9]), isNull);
    expect(decodeTitle('abc', const [true]), isNull);
  });

  group('lista de filmes e séries gravada', () {
    late Directory dir;
    late Storage storage;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('bbox_vod');
      storage = Storage(dir);
    });
    tearDown(() async {
      await storage.idle;
      dir.deleteSync(recursive: true);
    });

    final p = SavedPlaylist(
      source: 'f.m3u',
      channels: items(),
      updatedAt: DateTime.utc(2026),
    );

    File file() => File('${dir.path}/playlist_vod.json');

    test('leitura traz o catálogo montado, igual ao de sempre', () async {
      await storage.savePlaylist(p, PlaylistKind.vod);
      final back = await storage.loadPlaylist(PlaylistKind.vod);
      expect(back!.catalog, isNotNull);
      expect(dump(back.catalog!), dump(buildCatalog(p.channels)));
      expect(back.channels, p.channels);
    });

    test('arquivo sem os títulos é regravado com eles, 1 vez', () async {
      await storage.savePlaylist(p, PlaylistKind.vod);
      final before = file().readAsStringSync();
      final first = await storage.loadPlaylist(PlaylistKind.vod);
      await storage.idle;
      final after = file().readAsStringSync();
      expect(after, isNot(before));
      expect(after.split('\n')[1], contains('[1,"Breaking Bad'));
      // Segunda leitura: usa os títulos gravados, mesmo resultado.
      final second = await storage.loadPlaylist(PlaylistKind.vod);
      await storage.idle;
      expect(file().readAsStringSync(), after);
      expect(dump(second!.catalog!), dump(first!.catalog!));
      expect(second.channels, p.channels);
    });

    test('títulos lidos por um analisador antigo são lidos de novo', () async {
      await storage.savePlaylist(p, PlaylistKind.vod);
      await storage.loadPlaylist(PlaylistKind.vod);
      await storage.idle;
      // Simula o arquivo gravado pela versão antiga: sem a versão do
      // analisador no cabeçalho e com o nome cortado ("encontro Perfeito").
      final lines = file().readAsStringSync().split('\n');
      lines[0] = lines[0].replaceFirst(RegExp(r',"titles":\d+'), '');
      final i = lines.indexWhere((l) => l.contains('(Des)encontro'));
      lines[i] = lines[i].replaceFirst(
        RegExp(r',\[\d+,2015'),
        ',["encontro Perfeito",2015',
      );
      expect(lines[i], contains('"encontro Perfeito"'));
      file().writeAsStringSync(lines.join('\n'));

      final back = await storage.loadPlaylist(PlaylistKind.vod);
      await storage.idle;
      final names = back!.catalog!.movies.map((m) => m.name);
      expect(names, contains('(Des)encontro Perfeito'));
      expect(names, isNot(contains('encontro Perfeito')));
      expect(file().readAsStringSync(), isNot(contains('"encontro Perfeito"')));
    });

    test('canais não montam catálogo', () async {
      await storage.savePlaylist(p);
      expect((await storage.loadPlaylist())!.catalog, isNull);
    });

    test('hasPlaylist sem ler a lista', () async {
      expect(await storage.hasPlaylist(PlaylistKind.vod), isFalse);
      await storage.savePlaylist(p, PlaylistKind.vod);
      expect(await storage.hasPlaylist(PlaylistKind.vod), isTrue);
      expect(await storage.hasPlaylist(PlaylistKind.channels), isFalse);
    });
  });
}
