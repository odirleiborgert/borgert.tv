import 'package:bbox/app/providers.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/live/channel_logo.dart';
import 'package:bbox/features/live/live_screen.dart';
import 'package:bbox/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

/// Texto(s) dentro do widget que está com o foco agora.
String focusedText() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return '';
  final texts = <String>[];
  void visit(Element e) {
    final w = e.widget;
    if (w is Text && w.data != null) texts.add(w.data!);
    e.visitChildren(visit);
  }
  (ctx as Element).visitChildren(visit);
  return texts.join(' ');
}

Future<MemoryStorage> pumpLive(WidgetTester tester, {String? last}) async {
  final storage = MemoryStorage()
    ..playlist = SavedPlaylist(source: 's', channels: sampleChannels, updatedAt: DateTime(2026))
    ..lastChannelUrl = last;
  await tester.pumpWidget(ProviderScope(
    overrides: [storageProvider.overrideWith((ref) async => storage)],
    child: const BboxApp(home: LiveScreen()),
  ));
  await tester.pumpAndSettle();
  return storage;
}

Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  test('groupsOf: Todos + ordem de aparição', () {
    expect(groupsOf(sampleChannels), ['Todos', 'Esportes', 'Notícias']);
  });

  testWidgets('mostra categorias e canais', (tester) async {
    await pumpLive(tester);
    for (final t in ['Todos', 'Esportes', 'Notícias', 'Esporte 1', 'Jornal', 'Esporte 2']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
  });

  testWidgets('foco inicial no primeiro canal e ↓ desce', (tester) async {
    await pumpLive(tester);
    expect(focusedText(), contains('Esporte 1'));
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedText(), contains('Jornal'));
  });

  testWidgets('foco inicial no último canal assistido', (tester) async {
    await pumpLive(tester, last: 'http://e2');
    expect(focusedText(), contains('Esporte 2'));
  });

  testWidgets('← vai para categorias, → volta aos canais', (tester) async {
    await pumpLive(tester);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedText(), contains('Todos'));
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedText(), contains('Esporte'));
  });

  testWidgets('selecionar categoria filtra os canais', (tester) async {
    await pumpLive(tester);
    await tester.tap(find.text('Notícias'));
    await tester.pumpAndSettle();
    expect(find.text('Jornal'), findsOneWidget);
    expect(find.text('Esporte 1'), findsNothing);
  });

  testWidgets('logo que falha mostra a inicial', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: ChannelLogo(channel: sampleChannels[1])));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(find.text('J'), findsOneWidget);
  });

  testWidgets('Trocar lista pede confirmação', (tester) async {
    final storage = await pumpLive(tester);
    await tester.tap(find.text('Trocar lista'));
    await tester.pumpAndSettle();
    expect(find.text('Trocar de lista?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(storage.playlist, isNotNull);

    await tester.tap(find.text('Trocar lista'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trocar'));
    await tester.pumpAndSettle();
    expect(storage.playlist, isNull);
  });
}
