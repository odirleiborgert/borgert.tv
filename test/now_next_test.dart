import 'package:bbox/app/epg_provider.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/epg/now_next.dart';
import 'package:bbox/features/epg/schedule_panel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'epg_ui_helpers.dart';
import 'fakes.dart';

Future<void> pump(WidgetTester tester, Widget child) async {
  final storage = MemoryStorage()
    ..playlist = SavedPlaylist(
      source: 's',
      channels: sampleChannels,
      updatedAt: DateTime(2026),
      epgUrl: 'http://g/e.xml',
    )
    ..epg = sampleGuide();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        clockProvider.overrideWithValue(() => epgNow),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('agora e a seguir', (tester) async {
    await pump(tester, NowNext(channel: sampleChannels[0]));
    expect(find.text('Jornal da Band'), findsOneWidget);
    expect(find.text('20:00–21:00'), findsOneWidget);
    expect(find.text('a seguir: Futebol 21:00'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });

  testWidgets('canal sem programação', (tester) async {
    await pump(tester, NowNext(channel: sampleChannels[1]));
    expect(find.text('Sem programação'), findsOneWidget);
  });

  testWidgets('programação do dia com AO VIVO no atual', (tester) async {
    await pump(
      tester,
      SchedulePanel(channel: sampleChannels[0], onClose: () {}),
    );
    expect(find.text('Pré-jogo'), findsOneWidget);
    expect(find.text('Futebol'), findsOneWidget);
    expect(find.text('AO VIVO'), findsOneWidget);
  });
}
