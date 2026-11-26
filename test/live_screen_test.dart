import 'package:bbox/app/epg_provider.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/features/epg/schedule_panel.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/live/channel_logo.dart';
import 'package:bbox/features/live/live_screen.dart';
import 'package:bbox/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'epg_ui_helpers.dart';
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

  Future<void> pumpLiveWithGuide(WidgetTester tester) async {
    final storage = MemoryStorage()
      ..playlist = SavedPlaylist(
          source: 's', channels: sampleChannels, updatedAt: DateTime(2026), epgUrl: 'http://g/e.xml')
      ..epg = sampleGuide();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        clockProvider.overrideWithValue(() => epgNow),
      ],
      child: const BboxApp(home: LiveScreen()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('linha do canal mostra o programa atual', (tester) async {
    await pumpLiveWithGuide(tester);
    expect(find.text('Jornal da Band'), findsOneWidget);
    expect(find.text('Sem programação'), findsNWidgets(2));
  });

  testWidgets('G abre a programação do canal focado', (tester) async {
    await pumpLiveWithGuide(tester);
    await press(tester, LogicalKeyboardKey.keyG);
    expect(find.byType(SchedulePanel), findsOneWidget);
    expect(find.text('AO VIVO'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(SchedulePanel), findsNothing);
  });

  testWidgets('botão Guia abre as configurações do guia', (tester) async {
    await pumpLiveWithGuide(tester);
    await tester.tap(find.text('Guia'));
    await tester.pumpAndSettle();
    expect(find.text('Guia de programação'), findsOneWidget);
    expect(find.text('http://g/e.xml'), findsOneWidget);
  });

  testWidgets('diálogo do guia: seta para baixo sai do campo', (tester) async {
    await pumpLiveWithGuide(tester);
    await tester.tap(find.text('Guia'));
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.context?.widget is EditableText ||
        focusedText().isEmpty, isTrue);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedText(), anyOf('Cancelar', 'Atualizar agora', 'Salvar e atualizar'));
  });
}
