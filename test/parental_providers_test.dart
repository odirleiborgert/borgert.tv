import 'package:bbox/app/channel_providers.dart';
import 'package:bbox/app/parental_providers.dart';
import 'package:bbox/app/profile_providers.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/app/watch_providers.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/channel_prefs.dart';
import 'package:bbox/core/parental.dart';
import 'package:bbox/core/profiles.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/vod/favorites.dart';
import 'package:bbox/core/vod/watch_history.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const espn = Channel(
  number: 1,
  name: 'ESPN',
  url: 'http://espn',
  group: 'Esportes',
);
const hot = Channel(
  number: 2,
  name: 'Hot',
  url: 'http://hot',
  group: 'Adultos',
);
const gloob = Channel(
  number: 3,
  name: 'Gloob',
  url: 'http://gloob',
  group: 'Infantil',
);

const vodItems = [
  Channel(number: 1, name: 'Matrix (1999)', url: 'http://m', group: 'Ação'),
  Channel(number: 2, name: 'Proibido (2000)', url: 'http://p', group: 'XXX'),
  Channel(number: 3, name: 'Frozen (2013)', url: 'http://f', group: 'Infantil'),
];

const kidsProfile = Profile(id: 'k', name: 'Bia', avatar: 1, kids: true);

class PEnv {
  PEnv({bool locked = true, ProfileList? profiles}) {
    if (locked) storage.parental = ParentalSettings.off.withPin('1234');
    storage
      ..playlist = SavedPlaylist(
        source: 'c',
        channels: const [espn, hot, gloob],
        updatedAt: DateTime(2026),
      )
      ..vod = SavedPlaylist(
        source: 'v',
        channels: vodItems,
        updatedAt: DateTime(2026),
      )
      ..channelFavorites = Favorites.empty.toggle(channelKey(hot))
      ..recentChannels = RecentChannels.empty.touch(channelKey(hot));
    store = MemoryProfileStore(
      profiles ??
          const ProfileList([
            Profile(id: kMainProfileId, name: 'Principal', avatar: 0),
            kidsProfile,
          ]),
    );
    container = ProviderContainer(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        profileStoreProvider.overrideWith((ref) async => store),
      ],
    );
  }
  final storage = MemoryStorage();
  late final MemoryProfileStore store;
  late final ProviderContainer container;

  Future<List<String>> channels() async => [
    for (final c in await container.read(channelsProvider.future)) c.name,
  ];

  Future<List<String>> movies() async => [
    for (final m in (await container.read(vodCatalogProvider.future))!.movies)
      m.name,
  ];

  /// Espera parental e perfis carregarem (a regra depende deles).
  Future<void> ready() async {
    await container.read(parentalProvider.future);
    await container.read(profilesProvider.future);
  }
}

void main() {
  test(
    'bloqueio esconde canais adultos de canais, favoritos e recentes',
    () async {
      final e = PEnv();
      addTearDown(e.container.dispose);
      await e.ready();
      expect(e.container.read(contentRuleProvider), ContentRule.noAdult);
      expect(await e.channels(), ['ESPN', 'Gloob']);
      expect(await e.container.read(favoriteChannelsProvider.future), isEmpty);
      expect(await e.container.read(recentChannelListProvider.future), isEmpty);
    },
  );

  test('sem bloqueio tudo aparece', () async {
    final e = PEnv(locked: false);
    addTearDown(e.container.dispose);
    await e.ready();
    expect(e.container.read(contentRuleProvider), ContentRule.all);
    expect(await e.channels(), ['ESPN', 'Hot', 'Gloob']);
    expect(await e.movies(), ['Matrix', 'Proibido', 'Frozen']);
    expect(
      (await e.container.read(favoriteChannelsProvider.future)).single.name,
      'Hot',
    );
  });

  test('unlock com senha certa libera; errada não', () async {
    final e = PEnv();
    addTearDown(e.container.dispose);
    await e.ready();
    final u = e.container.read(adultUnlockedProvider.notifier);
    expect(u.unlock('0000'), isFalse);
    expect(await e.channels(), ['ESPN', 'Gloob']);
    expect(u.unlock('1234'), isTrue);
    expect(e.container.read(contentRuleProvider), ContentRule.all);
    expect(await e.channels(), ['ESPN', 'Hot', 'Gloob']);
    u.lock();
    expect(await e.channels(), ['ESPN', 'Gloob']);
  });

  test('trocar de perfil volta a bloquear', () async {
    final e = PEnv(
      profiles: const ProfileList([
        Profile(id: kMainProfileId, name: 'Principal', avatar: 0),
        Profile(id: 'b', name: 'B', avatar: 1),
      ]),
    );
    addTearDown(e.container.dispose);
    await e.ready();
    await e.container
        .read(activeProfileProvider.notifier)
        .select(kMainProfileId);
    e.container.read(adultUnlockedProvider.notifier).unlock('1234');
    expect(e.container.read(contentRuleProvider), ContentRule.all);
    await e.container.read(activeProfileProvider.notifier).select('b');
    expect(e.container.read(adultUnlockedProvider), isFalse);
    expect(e.container.read(contentRuleProvider), ContentRule.noAdult);
  });

  test('perfil kids só vê infantil mesmo liberado', () async {
    final e = PEnv();
    addTearDown(e.container.dispose);
    await e.ready();
    await e.container.read(activeProfileProvider.notifier).select('k');
    expect(e.container.read(activeProfileIsKidsProvider), isTrue);
    e.container.read(adultUnlockedProvider.notifier).unlock('1234');
    expect(e.container.read(contentRuleProvider), ContentRule.kidsOnly);
    expect(await e.channels(), ['Gloob']);
    expect(await e.movies(), ['Frozen']);
  });

  test(
    'catálogo filtrado esconde filme adulto do Continuar e favoritos',
    () async {
      final e = PEnv();
      e.storage
        ..favorites = Favorites.empty.toggle('proibido|2000')
        ..history = WatchHistory.empty.record(
          WatchEntry(
            key: 'proibido|2000',
            position: const Duration(minutes: 5),
            duration: const Duration(minutes: 90),
            updatedAt: DateTime(2026),
            url: 'http://p',
          ),
        );
      addTearDown(e.container.dispose);
      await e.ready();
      expect(await e.movies(), ['Matrix', 'Frozen']);
      expect(await e.container.read(continueMoviesProvider.future), isEmpty);
      expect(await e.container.read(favoriteMoviesProvider.future), isEmpty);
      e.container.read(adultUnlockedProvider.notifier).unlock('1234');
      expect(
        (await e.container.read(continueMoviesProvider.future))
            .single
            .movie
            .name,
        'Proibido',
      );
    },
  );

  test('disable e changePin exigem a senha', () async {
    final e = PEnv();
    addTearDown(e.container.dispose);
    await e.ready();
    final p = e.container.read(parentalProvider.notifier);
    expect(await p.changePin('0000', '9999'), isFalse);
    expect(await p.changePin('1234', '9999'), isTrue);
    expect(e.storage.parental.check('9999'), isTrue);
    expect(await p.disable('1234'), isFalse);
    expect(await p.disable('9999'), isTrue);
    expect(e.storage.parental.enabled, isFalse);
    expect(e.container.read(contentRuleProvider), ContentRule.all);
    await p.enable('4321');
    expect(e.storage.parental.check('4321'), isTrue);
    expect(e.container.read(contentRuleProvider), ContentRule.noAdult);
  });

  test('perfis add/edit com infantil', () async {
    final e = PEnv(locked: false, profiles: ProfileList.initial);
    addTearDown(e.container.dispose);
    final n = e.container.read(profilesProvider.notifier);
    final p = await n.add('Caio', 2, kids: true);
    expect(p!.kids, isTrue);
    await n.edit(p.id, kids: false);
    expect(e.store.list.byId(p.id)!.kids, isFalse);
  });

  test('Principal → trocar perfil → Principal volta a bloquear', () async {
    final e = PEnv();
    addTearDown(e.container.dispose);
    await e.ready();
    final active = e.container.read(activeProfileProvider.notifier);
    await active.select(kMainProfileId);
    e.container.read(adultUnlockedProvider.notifier).unlock('1234');
    expect(e.container.read(contentRuleProvider), ContentRule.all);
    active.signOut();
    await active.select(kMainProfileId);
    expect(e.container.read(adultUnlockedProvider), isFalse);
    expect(e.container.read(contentRuleProvider), ContentRule.noAdult);
  });
}
