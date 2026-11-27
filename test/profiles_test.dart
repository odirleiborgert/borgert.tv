import 'dart:io';

import 'package:bbox/core/channel.dart';
import 'package:bbox/core/profiles.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/vod/favorites.dart';
import 'package:bbox/core/vod/watch_history.dart';
import 'package:flutter_test/flutter_test.dart';

Directory tmp() {
  final d = Directory.systemTemp.createTempSync('perfis');
  addTearDown(() => d.deleteSync(recursive: true));
  return d;
}

WatchHistory hist(String key) => WatchHistory.empty.record(
  WatchEntry(
    key: key,
    position: const Duration(minutes: 5),
    duration: const Duration(minutes: 90),
    updatedAt: DateTime(2026),
    url: 'http://x',
  ),
);

void main() {
  test('inicial: só o Principal; até 10 perfis; nome obrigatório', () {
    var l = ProfileList.initial;
    expect(l.profiles.single.id, kMainProfileId);
    expect(l.profiles.single.name, 'Principal');
    expect(l.add('   ', 1), isNull);
    for (var i = 1; i < 10; i++) {
      l = l.add('P$i', i % kAvatarCount)!;
    }
    expect(l.profiles.length, 10);
    expect(l.add('Mais um', 0), isNull);
    expect(
      l.profiles.map((p) => p.id).toSet().length,
      10,
      reason: 'ids únicos',
    );
  });

  test('editar e apagar (nunca o último)', () {
    var l = ProfileList.initial.add('Ana', 3)!;
    final ana = l.profiles.last;
    l = l.update(ana.id, name: 'Ana Clara', avatar: 5);
    expect(l.byId(ana.id)!.name, 'Ana Clara');
    expect(l.byId(ana.id)!.avatar, 5);
    expect(l.update(ana.id, name: '  ').byId(ana.id)!.name, 'Ana Clara');
    l = l.remove(kMainProfileId);
    expect(l.profiles.single.id, ana.id);
    expect(
      l.remove(ana.id).profiles.single.id,
      ana.id,
      reason: 'não apaga o último',
    );
  });

  test(
    'ProfileStore: ida e volta; ausente ou corrompido → Principal',
    () async {
      final base = tmp();
      final store = ProfileStore(base);
      expect((await store.load()).profiles.single.id, kMainProfileId);
      final l = ProfileList.initial.add('Bia', 2)!;
      await store.save(l);
      expect((await ProfileStore(base).load()).profiles.map((p) => p.name), [
        'Principal',
        'Bia',
      ]);
      File('${base.path}/profiles.json').writeAsStringSync('{lixo');
      expect((await store.load()).profiles.single.id, kMainProfileId);
    },
  );

  test('pastas: Principal usa a principal; outros em profiles/<id>', () {
    final base = tmp();
    expect(profileDirFor(base, kMainProfileId).path, base.path);
    expect(profileDirFor(base, 'abc').path, '${base.path}/profiles/abc');
  });

  test('Storage: listas compartilhadas, dados pessoais separados', () async {
    final base = tmp();
    final main = Storage(base);
    final bia = Storage(base, profileDir: profileDirFor(base, 'bia'));
    await main.savePlaylist(
      SavedPlaylist(
        source: 'http://l',
        channels: const [
          Channel(number: 1, name: 'A', url: 'http://a', group: 'G'),
        ],
        updatedAt: DateTime(2026),
      ),
    );
    await main.saveWatchHistory(hist('filme-main'));
    await main.saveFavorites(Favorites.empty.toggle('f'));
    await main.saveLastChannelUrl('http://a');
    expect((await bia.loadPlaylist())!.channels.single.name, 'A');
    expect((await bia.loadWatchHistory()).entries, isEmpty);
    expect((await bia.loadFavorites()).keys, isEmpty);
    expect(await bia.loadLastChannelUrl(), isNull);
    await bia.saveWatchHistory(hist('filme-bia'));
    await bia.idle;
    expect((await Storage(base).loadWatchHistory()).entries.keys, [
      'filme-main',
    ]);
    await bia.deleteProfileData();
    expect((await bia.loadWatchHistory()).entries, isEmpty);
    expect(
      (await Storage(base).loadPlaylist()),
      isNotNull,
      reason: 'compartilhado fica',
    );
    expect((await Storage(base).loadWatchHistory()).entries.keys, [
      'filme-main',
    ]);
  });

  test('perfil infantil: JSON antigo, add e update', () {
    expect(
      Profile.fromJson(const {'id': 'a', 'name': 'A', 'avatar': 1}).kids,
      isFalse,
    );
    final l = ProfileList.initial.add('Bia', 2, kids: true)!;
    final bia = l.profiles.last;
    expect(bia.kids, isTrue);
    expect(Profile.fromJson(bia.toJson()).kids, isTrue);
    final off = l.update(bia.id, kids: false);
    expect(off.byId(bia.id)!.kids, isFalse);
    expect(off.update(bia.id, name: 'B').byId(bia.id)!.kids, isFalse);
    expect(l.update(bia.id, name: 'B').byId(bia.id)!.kids, isTrue);
    expect(ProfileList.initial.add('C', 0)!.profiles.last.kids, isFalse);
  });
}
