import 'dart:io';

import 'package:bbox/core/channel.dart';
import 'package:bbox/core/channel_prefs.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/vod/favorites.dart';
import 'package:flutter_test/flutter_test.dart';

Channel ch(int n, String name, {String url = ''}) => Channel(
  number: n,
  name: name,
  url: url.isEmpty ? 'http://c/$n' : url,
  group: 'G',
);

void main() {
  test('chave ignora acento e caixa; nome vazio usa a url', () {
    expect(
      channelKey(ch(1, 'Globo São Paulo')),
      channelKey(ch(2, 'GLOBO SAO PAULO', url: 'x')),
    );
    expect(channelKey(ch(3, '', url: 'http://u')), 'http://u');
  });

  test('recentes: topo, sem repetição, no máximo 20', () {
    var r = RecentChannels.empty;
    for (var i = 0; i < 25; i++) {
      r = r.touch('c$i');
    }
    expect(r.keys.length, 20);
    expect(r.keys.first, 'c24');
    r = r.touch('c10');
    expect(r.keys.first, 'c10');
    expect(r.keys.where((k) => k == 'c10').length, 1);
    expect(RecentChannels.fromJson(r.toJson()).keys, r.keys);
  });

  test('busca por nome sem acento e por número', () {
    final all = [
      ch(1, 'Esporte Total'),
      ch(12, 'Notícias 24h'),
      ch(120, 'Filmes'),
    ];
    expect(searchChannels(all, 'noticias').single.number, 12);
    expect(searchChannels(all, '12').map((c) => c.number), [12, 120]);
    expect(searchChannels(all, '  '), isEmpty);
  });

  test('canais das chaves: ordem das chaves, ignora sumidos', () {
    final all = [ch(1, 'A'), ch(2, 'B'), ch(3, 'C')];
    final list = channelsForKeys(all, [
      channelKey(all[2]),
      'sumiu',
      channelKey(all[0]),
    ]);
    expect(list.map((c) => c.name), ['C', 'A']);
  });

  test('mesmo nome em dois canais: os dois aparecem (não toca o errado)', () {
    final all = [
      ch(1, 'Globo', url: 'http://sp'),
      ch(2, 'B'),
      ch(3, 'Globo', url: 'http://rj'),
    ];
    final list = channelsForKeys(all, [channelKey(all[2])]);
    expect(list.map((c) => c.url), ['http://sp', 'http://rj']);
  });

  test('número digitado: até 4 dígitos', () {
    var n = const NumberEntry();
    for (final d in ['1', '2', '3', '4', '5']) {
      n = n.add(d);
    }
    expect(n.digits, '1234');
    expect(n.number, 1234);
    expect(const NumberEntry().number, isNull);
  });

  test('Storage guarda favoritos e recentes de canais', () async {
    final dir = Directory.systemTemp.createTempSync('ch');
    addTearDown(() => dir.deleteSync(recursive: true));
    final s = Storage(dir);
    await s.saveChannelFavorites(Favorites.empty.toggle('globo'));
    await s.saveRecentChannels(RecentChannels.empty.touch('a').touch('b'));
    final s2 = Storage(dir);
    expect((await s2.loadChannelFavorites()).keys, ['globo']);
    expect((await s2.loadRecentChannels()).keys, ['b', 'a']);
  });
}
