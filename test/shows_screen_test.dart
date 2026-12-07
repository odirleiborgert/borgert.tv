import 'package:bbox/app/open_external.dart';
import 'package:bbox/app/profile_providers.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/player/playable.dart';
import 'package:bbox/features/shows/shows_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const _ytList =
    'https://www.youtube.com/watch?v=u2ah9tWTkmk&list=PLHg022HMFzFCRq-5ZVR3hiiCkGPJ3Ur1D';
const _ytVideo = 'https://www.youtube.com/watch?v=Dhpwq1nMIT0';

final _entries = [
  const Channel(number: 1, name: 'Acústico', url: _ytList, group: 'Rock'),
  const Channel(number: 2, name: 'Clipe', url: _ytVideo, group: 'Rock'),
  const Channel(
    number: 3,
    name: 'Show A',
    url: 'http://cdn/a.mp4',
    group: 'Diretos',
  ),
  const Channel(number: 4, name: 'Clipe B', url: _ytVideo, group: 'Diretos'),
  const Channel(
    number: 5,
    name: 'Show C',
    url: 'http://cdn/c.m3u8',
    group: 'Diretos',
  ),
];

Future<(List<String>, List<Playable>)> _pump(
  WidgetTester tester,
  MemoryStorage storage, {
  bool youtubeOk = true,
}) async {
  final opened = <String>[];
  final played = <Playable>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        profileStoreProvider.overrideWith((ref) async => MemoryProfileStore()),
        openYoutubeProvider.overrideWithValue((url) async {
          opened.add(url);
          return youtubeOk;
        }),
        playVodProvider.overrideWithValue((_, p) async => played.add(p)),
      ],
      child: const MaterialApp(home: Scaffold(body: ShowsScreen())),
    ),
  );
  await tester.pumpAndSettle();
  return (opened, played);
}

void main() {
  test('fileiras por group-title, na ordem da lista', () {
    final rows = groupShows(_entries);
    expect(rows.map((r) => r.$1), ['Rock', 'Diretos']);
    expect(rows.first.$2.map((i) => i.name), ['Acústico', 'Clipe']);
  });

  test('link direto segue para o próximo link direto da fileira', () async {
    final row = groupShows(_entries)[1].$2;
    final p = showPlayable(row, 0);
    expect(p.source.url, 'http://cdn/a.mp4');
    expect(p.nextLabel, 'Show C');
    final next = await p.next!();
    expect(next!.source.url, 'http://cdn/c.m3u8');
    expect(next.next, isNull);
  });

  testWidgets('sem lista → botão para adicionar', (tester) async {
    await _pump(tester, MemoryStorage());
    expect(find.text('Adicionar lista de shows'), findsOneWidget);
  });

  testWidgets('YouTube abre fora; link direto toca no app', (tester) async {
    final storage = MemoryStorage()
      ..shows = SavedPlaylist(
        source: 'http://l',
        channels: _entries,
        updatedAt: DateTime(2026),
      );
    final (opened, played) = await _pump(tester, storage);
    expect(find.text('Rock'), findsOneWidget);
    expect(find.text('Diretos'), findsOneWidget);
    expect(find.text('Playlist · YouTube'), findsOneWidget);

    await tester.tap(find.text('Acústico').last);
    await tester.pumpAndSettle();
    expect(opened, [_ytList]);

    await tester.tap(find.text('Show A').last);
    await tester.pumpAndSettle();
    expect(played.single.source.url, 'http://cdn/a.mp4');
  });

  testWidgets('sem app do YouTube → aviso', (tester) async {
    final storage = MemoryStorage()
      ..shows = SavedPlaylist(
        source: 'http://l',
        channels: _entries,
        updatedAt: DateTime(2026),
      );
    await _pump(tester, storage, youtubeOk: false);
    await tester.tap(find.text('Clipe').last);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Não encontrei o app do YouTube'),
      findsOneWidget,
    );
  });
}
