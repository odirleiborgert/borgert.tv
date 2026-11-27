import 'dart:io';

import 'package:bbox/app/profile_providers.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/app/watch_providers.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/profiles.dart';
import 'package:bbox/core/storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

(ProviderContainer, Directory) make() {
  final base = Directory.systemTemp.createTempSync('perfis_prov');
  addTearDown(() => base.deleteSync(recursive: true));
  final c = ProviderContainer(
    overrides: [baseDirProvider.overrideWith((ref) async => base)],
  );
  addTearDown(c.dispose);
  return (c, base);
}

void record(ProviderContainer c, String key) => c
    .read(watchHistoryProvider.notifier)
    .record(
      key: key,
      position: const Duration(minutes: 5),
      duration: const Duration(minutes: 90),
      url: 'http://x',
    );

Future<String> addBia(ProviderContainer c) async {
  await c.read(profilesProvider.future);
  final p = await c.read(profilesProvider.notifier).add('Bia', 2);
  return p!.id;
}

void main() {
  test('histórico separado entre perfis', () async {
    final (c, _) = make();
    final bia = await addBia(c);
    await c.read(watchHistoryProvider.future);
    record(c, 'filme-main');
    await c.read(watchHistoryProvider.notifier).flush();
    await c.read(activeProfileProvider.notifier).select(bia);
    expect((await c.read(watchHistoryProvider.future)).entries, isEmpty);
    record(c, 'filme-bia');
    await c.read(watchHistoryProvider.notifier).flush();
    c.read(activeProfileProvider.notifier).signOut();
    expect((await c.read(watchHistoryProvider.future)).entries.keys, [
      'filme-main',
    ]);
    expect(c.read(profilesProvider).value!.profiles.length, 2);
  });

  test('progresso pendente ao trocar vai para o perfil antigo', () async {
    final (c, base) = make();
    final bia = await addBia(c);
    await c.read(watchHistoryProvider.future);
    record(c, 'filme-main'); // sem flush: ainda no debounce de 2 s
    await c.read(activeProfileProvider.notifier).select(bia);
    expect((await c.read(watchHistoryProvider.future)).entries, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect((await Storage(base).loadWatchHistory()).entries.keys, [
      'filme-main',
    ]);
    final biaStore = Storage(base, profileDir: profileDirFor(base, bia));
    expect((await biaStore.loadWatchHistory()).entries, isEmpty);
  });

  test('lista de canais é compartilhada e não recarrega ao trocar', () async {
    final (c, base) = make();
    await Storage(base).savePlaylist(
      SavedPlaylist(
        source: 'http://l',
        channels: const [
          Channel(number: 1, name: 'A', url: 'http://a', group: 'G'),
        ],
        updatedAt: DateTime(2026),
      ),
    );
    final bia = await addBia(c);
    final before = await c.read(playlistProvider.future);
    await c.read(activeProfileProvider.notifier).select(bia);
    final after = await c.read(playlistProvider.future);
    expect(identical(before, after), isTrue);
  });

  test('apagar o perfil ativo sai dele e apaga os dados dele', () async {
    final (c, base) = make();
    final bia = await addBia(c);
    await c.read(activeProfileProvider.notifier).select(bia);
    await c.read(watchHistoryProvider.future);
    record(c, 'filme-bia');
    await c.read(watchHistoryProvider.notifier).flush();
    await c.read(profilesProvider.notifier).remove(bia);
    expect(c.read(activeProfileProvider), isNull);
    expect(c.read(profilesProvider).value!.profiles.single.id, kMainProfileId);
    expect((await ProfileStore(base).load()).profiles.length, 1);
    expect((await c.read(watchHistoryProvider.future)).entries, isEmpty);
  });

  test('gravação pendente que dispara depois de sair do perfil fica no perfil certo', () async {
    final (c, base) = make();
    final bia = await addBia(c);
    await c.read(activeProfileProvider.notifier).select(bia);
    await c.read(watchHistoryProvider.future);
    record(c, 'filme-bia'); // debounce de 2 s
    c.read(activeProfileProvider.notifier).signOut(); // ninguém ouvindo
    await Future<void>.delayed(const Duration(milliseconds: 2400));
    expect(
      (await Storage(base).loadWatchHistory()).entries,
      isEmpty,
      reason: 'não vai para o Principal',
    );
    final biaStore = Storage(base, profileDir: profileDirFor(base, bia));
    expect((await biaStore.loadWatchHistory()).entries.keys, ['filme-bia']);
  });

  test(
    'apagar o Principal: o perfil que sobrou continua com os dados dele',
    () async {
      final (c, _) = make();
      final bia = await addBia(c);
      await c.read(activeProfileProvider.notifier).select(bia);
      await c.read(watchHistoryProvider.future);
      record(c, 'filme-bia');
      await c.read(watchHistoryProvider.notifier).flush();
      await c.read(profilesProvider.notifier).remove(kMainProfileId);
      c
          .read(activeProfileProvider.notifier)
          .signOut(); // como abrir o app de novo
      expect((await c.read(watchHistoryProvider.future)).entries.keys, [
        'filme-bia',
      ]);
    },
  );

  test(
    'apagar o perfil ativo com gravação pendente não recria a pasta dele',
    () async {
      final (c, base) = make();
      final bia = await addBia(c);
      await c.read(activeProfileProvider.notifier).select(bia);
      await c.read(watchHistoryProvider.future);
      record(c, 'filme-bia');
      await c.read(profilesProvider.notifier).remove(bia);
      await Future<void>.delayed(const Duration(milliseconds: 2400));
      expect(profileDirFor(base, bia).existsSync(), isFalse);
      expect((await Storage(base).loadWatchHistory()).entries, isEmpty);
    },
  );
}
