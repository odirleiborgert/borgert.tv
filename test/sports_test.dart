import 'package:bbox/app/epg_provider.dart';
import 'package:bbox/app/parental_providers.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/app/sports_provider.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/sports/sport_event.dart';
import 'package:bbox/core/sports/sports_channels.dart';
import 'package:bbox/core/sports/sports_sources.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/player/player_screen.dart';
import 'package:bbox/features/sports/sports_screen.dart';
import 'package:bbox/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'fakes.dart';

final now = DateTime(2026, 11, 30, 13, 0);

Map<String, Object?> game365(
  int id,
  String home,
  String away, {
  String start = '2026-11-30T16:45:00-03:00',
  int statusGroup = 2,
  double homeScore = -1,
  double awayScore = -1,
  String clock = '',
  bool tv = true,
}) => {
  'id': id,
  'sportId': 1,
  'competitionId': 17,
  'competitionDisplayName': 'Campeonato Italiano',
  'startTime': start,
  'statusGroup': statusGroup,
  'shortStatusText': statusGroup == 3 ? '2º' : 'Prog.',
  'gameTimeDisplay': clock,
  'hasTVNetworks': tv,
  'homeCompetitor': {
    'id': 1,
    'name': home,
    'score': homeScore,
    'imageVersion': 2,
  },
  'awayCompetitor': {'id': 2, 'name': away, 'score': awayScore},
};

Map<String, Object?> list365(List<Map<String, Object?>> games) => {
  'sports': [
    {'id': 1, 'name': 'Futebol'},
  ],
  'competitions': [
    {'id': 17, 'name': 'Italiano', 'countryId': 4, 'imageVersion': 3},
  ],
  'games': games,
};

const channels = [
  Channel(number: 10, name: 'SporTV 2', url: 'http://sportv2', group: 'E'),
  Channel(number: 11, name: 'CazeTV', url: 'http://caze', group: 'E'),
  Channel(number: 12, name: 'Disney+ 02', url: 'http://d2', group: 'E'),
  Channel(number: 13, name: 'Disney+ 01', url: 'http://d1', group: 'E'),
  Channel(number: 14, name: 'X Sports', url: 'http://x', group: 'E'),
  Channel(number: 15, name: 'Premiere 2', url: 'http://p2', group: 'E'),
  Channel(number: 16, name: 'Premiere Clubes', url: 'http://pc', group: 'E'),
  Channel(number: 17, name: 'Record SP', url: 'http://rsp', group: 'A'),
  Channel(number: 18, name: 'Record', url: 'http://r', group: 'A'),
  Channel(number: 19, name: 'TNT', url: 'http://tnt', group: 'F'),
  Channel(number: 20, name: 'Band Sports', url: 'http://bs', group: 'E'),
  Channel(number: 21, name: 'GE TV', url: 'http://ge', group: 'E'),
  Channel(
    number: 22,
    name: 'Amazon Prime Video 01',
    url: 'http://a1',
    group: 'E',
  ),
  Channel(number: 23, name: 'ESPN 2', url: 'http://espn2', group: 'E'),
];

/// 365Scores de mentira: agenda, canais por jogo e placares em memória.
class Fake365 extends Scores365 {
  Fake365() : super(http.Client());
  List<SportEvent> scheduleResult = const [];
  Map<String, List<String>> tv = {};
  List<SportEvent> scores = const [];
  bool down = false;
  int channelCalls = 0;

  @override
  Future<List<SportEvent>> schedule(DateTime from, DateTime to) async {
    if (down) throw const SportsLoadException('fora');
    // Só a primeira consulta (hoje e amanhã) devolve jogos.
    return from.day == now.day ? scheduleResult : const [];
  }

  @override
  Future<List<String>> channels(String gameId) async {
    channelCalls++;
    return tv[gameId] ?? const [];
  }

  @override
  Future<List<SportEvent>> games(List<String> ids) async => scores;
}

class FakeSaimo extends SaimoSchedule {
  FakeSaimo() : super(http.Client());
  List<SportEvent> result = const [];
  bool down = false;
  @override
  Future<List<SportEvent>> load() async {
    if (down) throw const SportsLoadException('fora também');
    return result;
  }
}

SportEvent ev(
  String id, {
  DateTime? start,
  SportStatus status = SportStatus.scheduled,
  List<String> channels = const [],
}) => SportEvent(
  id: id,
  league: 'Liga',
  home: SportTeam('Casa $id'),
  away: SportTeam('Fora $id'),
  start: start ?? now.add(const Duration(hours: 1)),
  status: status,
  channelNames: channels,
);

void main() {
  group('365Scores', () {
    test('lê jogos, placar, tempo, escudos e esporte', () {
      final list = parse365Games(
        list365([
          game365(
            1,
            'México Sub-17',
            'Argentina Sub-17',
            statusGroup: 3,
            homeScore: 1,
            awayScore: 0,
            clock: "90'",
          ),
          game365(2, 'Cagliari', 'AC Milan'),
          game365(3, 'Sem TV', 'Fora', tv: false),
        ]),
        onlyWithTv: true,
      );
      expect(list.map((e) => e.id), ['365:1', '365:2']);
      final live = list.first;
      expect(live.status, SportStatus.live);
      expect((live.homeScore, live.awayScore, live.clock), ('1', '0', "90'"));
      expect(live.sport, 'Futebol');
      expect(live.league, 'Campeonato Italiano');
      expect(live.home.logo, contains('/v2/Competitors/1'));
      expect(live.leagueLogo, contains('/Competitions/17'));
      final pre = list[1];
      expect(pre.status, SportStatus.scheduled);
      expect(pre.hasScore, isFalse, reason: '-1 = ainda sem placar');
      expect(pre.start, DateTime.parse('2026-11-30T19:45:00Z'));
    });

    test('formato inesperado vira erro de agenda', () {
      expect(
        () => parse365Games({'x': 1}),
        throwsA(isA<SportsLoadException>()),
      );
    });
  });

  test('Saimo: canais pelo nome curto, placar e liga sem o país', () {
    final list = parseSaimoEvents([
      {
        'players': [
          'https://saimo-tv/canal/sportv-2',
          'https://saimo-tv/canal/cazetv',
        ],
        'time_start': '2026-11-30T10:00:00-03:00',
        'teams': {
          'home': {'name': 'Brasil Sub-17', 'image': 'http://b.png'},
          'away': {'name': 'Moçambique Sub-17'},
        },
        'league': {'name': 'Internacional, Mundial Sub-17 - 16 avos'},
        'estado': 'in',
        'placar': '3 x 0',
        'tempo': "80'",
      },
    ]);
    final e = list.single;
    expect(e.channelNames, ['sportv-2', 'cazetv']);
    expect(e.status, SportStatus.live);
    expect((e.homeScore, e.awayScore, e.clock), ('3', '0', "80'"));
    expect(e.league, 'Mundial Sub-17 - 16 avos');
    expect(e.home.logo, 'http://b.png');
  });

  test('canais da agenda → canais da lista', () {
    final m = SportsChannelMatcher(channels);
    String? name(String n) => m.match(n)?.name;
    // 365Scores
    expect(name('SporTV 2'), 'SporTV 2');
    expect(name('CazéTV'), 'CazeTV');
    expect(name('Xsports'), 'X Sports');
    expect(name('Disney+'), 'Disney+ 01', reason: 'o de menor número');
    expect(name('Premiere'), 'Premiere Clubes');
    expect(name('ESPN2'), 'ESPN 2');
    expect(name('BANDSPORT'), 'Band Sports');
    expect(name('TNT Sports'), 'TNT');
    expect(name('Record TV'), 'Record');
    expect(name('GETV'), 'GE TV');
    expect(name('Amazon Prime'), 'Amazon Prime Video 01');
    expect(name('Youtube ESPN Brasil'), isNull);
    expect(name('AppleTV+'), isNull);
    // Saimo
    expect(name('sportv-2'), 'SporTV 2');
    expect(name('premiere-clubes'), 'Premiere Clubes');
    expect(name('disney-01'), 'Disney+ 01');
    expect(name('record-sp'), 'Record SP');
    expect(name('amazon-prime-video-01'), 'Amazon Prime Video 01');
    // Sem repetir o mesmo canal.
    expect(m.matchAll(['CazéTV', 'cazetv', 'Nada']).map((c) => c.name), [
      'CazeTV',
    ]);
  });

  test('agrupa em Ao vivo / Hoje / Amanhã / Próximos dias', () {
    final events = [
      ev('depois', start: now.add(const Duration(days: 2))),
      ev('amanha', start: now.add(const Duration(days: 1))),
      ev('hoje', start: now.add(const Duration(hours: 3))),
      ev('vivo', start: now, status: SportStatus.live),
      ev('fim', status: SportStatus.ended),
      ev('velho', start: now.subtract(const Duration(hours: 6))),
    ];
    final groups = groupSportEvents(events, (e) => e, now);
    expect(
      [
        for (final (s, l) in groups)
          '${s.title}: ${l.map((e) => e.id).join(',')}',
      ],
      [
        'Ao vivo agora: vivo',
        'Hoje: hoje',
        'Amanhã: amanha',
        'Próximos dias: depois',
      ],
    );
  });

  group('agenda', () {
    late Fake365 api;
    late FakeSaimo saimo;
    late DateTime clock;

    ProviderContainer container() {
      final c = ProviderContainer(
        overrides: [
          scores365Provider.overrideWithValue(api),
          saimoScheduleProvider.overrideWithValue(saimo),
          clockProvider.overrideWithValue(() => clock),
          storageProvider.overrideWith(
            (ref) async => MemoryStorage()
              ..playlist = SavedPlaylist(
                source: 's',
                channels: channels,
                updatedAt: DateTime(2026),
              ),
          ),
        ],
      );
      addTearDown(c.dispose);
      c.listen(sportsProvider, (_, _) {});
      return c;
    }

    setUp(() {
      api = Fake365();
      saimo = FakeSaimo();
      clock = now;
    });

    Future<List<SportGame>> games(ProviderContainer c) async {
      await c.read(sportsProvider.future);
      await c.read(channelsProvider.future);
      // Canais dos jogos chegam em segundo plano.
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      return c.read(sportGamesProvider).value!;
    }

    test('365Scores: busca os canais e mostra só jogos da lista', () async {
      api.scheduleResult = [ev('365:1'), ev('365:2'), ev('365:3')];
      api.tv = {
        '365:1': ['SporTV 2', 'Youtube SporTV'],
        '365:2': ['AppleTV+'],
      };
      final c = container();
      final list = await games(c);
      expect(list.map((g) => g.event.id), ['365:1']);
      expect(list.single.channels.map((ch) => ch.name), ['SporTV 2']);
      expect(c.read(sportsProvider).value!.pendingChannels, 0);
      expect(c.read(sportsProvider).value!.source, SportsSource.scores365);
    });

    test('365Scores fora: usa a agenda do SaimoTV', () async {
      api.down = true;
      saimo.result = [
        ev('saimo:1', channels: ['cazetv']),
      ];
      final c = container();
      final list = await games(c);
      expect(c.read(sportsProvider).value!.source, SportsSource.saimo);
      expect(list.single.channels.single.name, 'CazeTV');
    });

    test('as duas fora: erro (a tela oferece tentar de novo)', () async {
      api.down = true;
      saimo.down = true;
      final c = container();
      await expectLater(
        c.read(sportsProvider.future),
        throwsA(isA<SportsLoadException>()),
      );
    });

    test(
      'a cada 3 min atualiza o placar sem buscar os canais de novo',
      () async {
        api.scheduleResult = [ev('365:1', start: now)];
        api.tv = {
          '365:1': ['CazéTV'],
        };
        final c = container();
        await games(c);
        expect(api.channelCalls, 1);
        api.scores = [
          ev(
            '365:1',
            start: now,
            status: SportStatus.live,
          ).copyWith(homeScore: '2', awayScore: '1', clock: "30'"),
        ];
        clock = now.add(sportsTick);
        await c.read(sportsProvider.notifier).tick();
        final e = c.read(sportsProvider).value!.events.single;
        expect(
          (e.status, e.homeScore, e.awayScore, e.clock),
          (SportStatus.live, '2', '1', "30'"),
        );
        expect(e.channelNames, ['CazéTV']);
        // Meia hora depois: agenda inteira de novo, canais já guardados.
        clock = now.add(sportsFullReload);
        await c.read(sportsProvider.notifier).tick();
        expect(api.channelCalls, 1);
        expect(c.read(sportsProvider).value!.events.single.channelNames, [
          'CazéTV',
        ]);
      },
    );
  });

  group('tela', () {
    final opened = <(List<Channel>, int)>[];

    Future<void> pump(WidgetTester tester, List<SportEvent> events) async {
      opened.clear();
      final saimo = FakeSaimo()..result = events;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            scores365Provider.overrideWithValue(Fake365()..down = true),
            saimoScheduleProvider.overrideWithValue(saimo),
            clockProvider.overrideWithValue(() => now),
            storageProvider.overrideWith(
              (ref) async => MemoryStorage()
                ..playlist = SavedPlaylist(
                  source: 's',
                  channels: channels,
                  updatedAt: DateTime(2026),
                ),
            ),
            playChannelsProvider.overrideWithValue(
              (context, list, i) async => opened.add((list, i)),
            ),
          ],
          child: const BboxApp(home: SportsScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('grupos, placar ao vivo e canais da lista', (tester) async {
      await pump(tester, [
        ev(
          'a',
          start: now,
          status: SportStatus.live,
          channels: ['cazetv'],
        ).copyWith(homeScore: '3', awayScore: '0', clock: "80'"),
        ev(
          'b',
          start: now.add(const Duration(hours: 4)),
          channels: ['sportv-2'],
        ),
        ev('c', channels: ['canal-que-nao-existe']),
      ]);
      expect(find.text('Ao vivo agora'), findsOneWidget);
      expect(find.text('Hoje'), findsOneWidget);
      expect(find.text('AO VIVO'), findsOneWidget);
      expect(find.text('3  x  0'), findsOneWidget);
      expect(find.text("80'"), findsOneWidget);
      expect(find.text('17:00'), findsOneWidget);
      expect(find.text('SporTV 2'), findsOneWidget);
      expect(find.text('Casa c'), findsNothing, reason: 'sem canal na lista');
    });

    testWidgets('OK: um canal abre direto', (tester) async {
      await pump(tester, [
        ev('a', channels: ['sportv-2']),
      ]);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(opened.single.$1.single.name, 'SporTV 2');
    });

    testWidgets('OK: vários canais pede para escolher', (tester) async {
      await pump(tester, [
        ev('a', channels: ['sportv-2', 'cazetv']),
      ]);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Onde assistir'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final (list, i) = opened.single;
      expect(list.map((c) => c.name), ['SporTV 2', 'CazeTV']);
      expect(i, 1);
    });

    testWidgets('sem jogos nos canais da lista: avisa', (tester) async {
      await pump(tester, [
        ev('a', channels: ['nada']),
      ]);
      expect(find.text('Nenhum jogo nos canais da sua lista'), findsOneWidget);
    });
  });
}
