import 'package:bbox/app/home_gate.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/lists/lists_screen.dart';
import 'package:bbox/features/live/live_screen.dart';
import 'package:bbox/features/onboarding/welcome_screen.dart';
import 'package:bbox/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'focus_helpers.dart';

Future<void> pumpHome(WidgetTester tester, MemoryStorage storage) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        tmdbTokenProvider.overrideWithValue(''),
      ],
      child: const BboxApp(home: HomeGate()),
    ),
  );
  await tester.pumpAndSettle();
}

SavedPlaylist pl() => SavedPlaylist(
  source: 'http://l',
  channels: sampleChannels,
  updatedAt: DateTime(2026),
);

void main() {
  testWidgets('sem listas → boas-vindas', (tester) async {
    await pumpHome(tester, MemoryStorage());
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.text('Adicionar lista de canais'), findsOneWidget);
    expect(find.text('Adicionar lista de filmes e séries'), findsOneWidget);
  });

  testWidgets('com canais → abas e Ao vivo', (tester) async {
    await pumpHome(tester, MemoryStorage()..playlist = pl());
    for (final t in ['Ao vivo', 'Filmes', 'Séries', 'Listas']) {
      expect(find.text(t), findsWidgets, reason: t);
    }
    expect(find.byType(LiveScreen), findsOneWidget);
  });

  testWidgets('só filmes → abre em Filmes; Ao vivo pede lista de canais', (
    tester,
  ) async {
    await pumpHome(tester, MemoryStorage()..vod = pl());
    expect(find.text('Esportes'), findsOneWidget);
    await tester.tap(find.text('Ao vivo'));
    await tester.pumpAndSettle();
    expect(find.text('Adicione uma lista de canais'), findsOneWidget);
  });

  testWidgets('Filmes sem lista de filmes pede a lista', (tester) async {
    await pumpHome(tester, MemoryStorage()..playlist = pl());
    await tester.tap(find.text('Filmes'));
    await tester.pumpAndSettle();
    expect(find.text('Adicione uma lista de filmes e séries'), findsOneWidget);
  });

  testWidgets('abas pelo controle: ↑ chega às abas, → e Enter trocam', (
    tester,
  ) async {
    await pumpHome(tester, MemoryStorage()..vod = pl());
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    expect(['Ao vivo', 'Filmes', 'Séries', 'Listas'], contains(focusedText()));
    // anda até "Listas" e entra
    for (var i = 0; i < 4 && focusedText() != 'Listas'; i++) {
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
    }
    expect(focusedText(), 'Listas');
    await pressKey(tester, LogicalKeyboardKey.enter);
    expect(find.byType(ListsScreen), findsOneWidget);
  });
}
