import 'package:bbox/app/epg_provider.dart';
import 'package:bbox/app/profile_providers.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/core/playback_prefs.dart';
import 'package:bbox/core/profiles.dart';
import 'package:bbox/core/vod/watch_history.dart';
import 'package:flutter/services.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/playlist_loader.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/core/xtream.dart';
import 'package:bbox/features/lists/lists_screen.dart';
import 'package:bbox/features/epg/epg_settings_dialog.dart';
import 'package:bbox/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

var now = DateTime(2026, 11, 26, 12);
var profiles = MemoryProfileStore();

/// Toca numa seção do menu de Ajustes.
Future<void> openSection(WidgetTester tester, String name) async {
  await tester.tap(find.text(name).first);
  await tester.pumpAndSettle();
}

Future<MemoryStorage> pumpLists(WidgetTester tester, {int status = 200}) async {
  final storage = MemoryStorage()
    ..playlist = SavedPlaylist(
      source: 'http://lista/canais.m3u',
      channels: sampleChannels,
      updatedAt: DateTime(2026, 11, 26, 9, 10),
    )
    ..vod = SavedPlaylist(
      source: r'C:\listas\filmes.m3u',
      channels: sampleChannels.take(2).toList(),
      updatedAt: DateTime(2026, 11, 26, 9, 30),
    );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        profileStoreProvider.overrideWith((ref) async => profiles),
        clockProvider.overrideWithValue(() => now),
        playlistLoaderProvider.overrideWithValue(
          PlaylistLoader(
            MockClient((_) async => http.Response('erro', status)),
          ),
        ),
      ],
      child: const BboxApp(home: Scaffold(body: ListsScreen())),
    ),
  );
  await tester.pumpAndSettle();
  return storage;
}

void main() {
  testWidgets('mostra as duas listas com contagem, origem e data', (
    tester,
  ) async {
    await pumpLists(tester);
    expect(find.text('Canais'), findsOneWidget);
    expect(find.text('Filmes e séries'), findsOneWidget);
    expect(find.text('3 canais'), findsOneWidget);
    expect(find.text('2 itens'), findsOneWidget);
    expect(find.textContaining('link:'), findsOneWidget);
    expect(find.textContaining('arquivo: filmes.m3u'), findsOneWidget);
    expect(find.text('atualizada 26/11 09:10'), findsOneWidget);
    expect(find.text('Atualizar'), findsOneWidget);
    expect(find.text('Importar de novo'), findsOneWidget);
  });

  testWidgets('remover filmes pede confirmação e mantém canais', (
    tester,
  ) async {
    final storage = await pumpLists(tester);
    await tester.tap(find.text('Remover').last);
    await tester.pumpAndSettle();
    expect(find.text('Remover a lista de filmes e séries?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(storage.vod, isNotNull);
    await tester.tap(find.text('Remover').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remover'));
    await tester.pumpAndSettle();
    expect(storage.vod, isNull);
    expect(storage.playlist, isNotNull);
    // Filmes e séries, Destaques e Shows (que o teste não preenche).
    expect(find.text('Nenhuma lista'), findsNWidgets(3));
  });

  testWidgets('atualizar com erro mostra a mensagem e mantém a lista', (
    tester,
  ) async {
    final storage = await pumpLists(tester, status: 404);
    await tester.tap(find.text('Atualizar'));
    await tester.pumpAndSettle();
    expect(find.text('Não consegui baixar essa lista'), findsOneWidget);
    expect(storage.playlist!.channels, sampleChannels);
  });

  testWidgets('Limpar histórico pede confirmação e apaga o progresso', (
    tester,
  ) async {
    final storage = await pumpLists(tester);
    await openSection(tester, 'Histórico');
    await tester.tap(find.text('Limpar histórico'));
    await tester.pumpAndSettle();
    expect(find.text('Apagar o histórico de filmes e séries?'), findsOneWidget);
    await tester.tap(find.text('Apagar'));
    await tester.pumpAndSettle();
    expect(storage.historySaves, 1);
    expect(storage.history.entries, isEmpty);
  });

  testWidgets('Listas mostra Xtream sem a senha', (tester) async {
    final storage = MemoryStorage()
      ..playlist = SavedPlaylist(
        source: 'http://s:8080',
        channels: sampleChannels,
        updatedAt: DateTime(2026, 11, 26, 9, 10),
        xtream: const XtreamLogin(
          server: 'http://s:8080',
          username: 'u',
          password: 'segredo',
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageProvider.overrideWith((ref) async => storage)],
        child: const BboxApp(home: Scaffold(body: ListsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Xtream: s:8080 · u'), findsOneWidget);
    expect(find.textContaining('segredo'), findsNothing);
    expect(find.text('Atualizar'), findsOneWidget);
  });

  testWidgets('diálogo do guia não mostra a senha do Xtream', (tester) async {
    const x = XtreamLogin(
      server: 'http://s:8080',
      username: 'u',
      password: 'segredo',
    );
    final storage = MemoryStorage()
      ..playlist = SavedPlaylist(
        source: 'http://s:8080',
        channels: sampleChannels,
        updatedAt: DateTime(2026),
        xtream: x,
        epgUrl: x.epgUrl,
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageProvider.overrideWith((ref) async => storage)],
        child: const BboxApp(home: Scaffold(body: SizedBox())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await ProviderScope.containerOf(
        tester.element(find.byType(SizedBox).first),
      ).read(playlistProvider.future);
    });
    showEpgSettingsDialog(tester.element(find.byType(SizedBox).first));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text.contains('segredo'), isFalse);
    expect(find.textContaining('segredo'), findsNothing);
  });

  group('Ajustes', () {
    setUp(() {
      now = DateTime(2026, 11, 26, 12);
      profiles = MemoryProfileStore();
    });

    testWidgets('menu com as seções e Minhas listas aberta', (tester) async {
      await pumpLists(tester);
      for (final t in [
        'Minhas listas',
        'Guia de programação',
        'Perfis',
        'Controle parental',
        'Histórico',
        'Sobre',
      ]) {
        expect(find.text(t), findsWidgets, reason: t);
      }
      expect(find.text('3 canais'), findsOneWidget);
      expect(find.text('Ligar'), findsNothing);
    });

    testWidgets('foco no menu troca a seção, → entra e ← volta', (
      tester,
    ) async {
      await pumpLists(tester);
      Focus.of(tester.element(find.text('Minhas listas').first)).requestFocus();
      await tester.pumpAndSettle();
      // 7 seções: 6 ↓ chegam em Sobre.
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(find.text('Versão $kAppVersion'), findsOneWidget);
      expect(find.text('3 canais'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(find.textContaining('no Continuar assistindo'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(focusedLabel(), 'Limpar histórico');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(focusedLabel(), 'Histórico');
    });

    testWidgets('selo em dia e atualizada há N dias', (tester) async {
      now = DateTime(2026, 11, 26, 20);
      await pumpLists(tester);
      // Canais é link (selo); filmes é arquivo (sem selo).
      expect(find.text('● em dia'), findsOneWidget);
      now = DateTime(2026, 11, 29, 10);
      await pumpLists(tester);
      expect(find.text('● atualizada há 3 dias'), findsOneWidget);
      now = DateTime(2026, 11, 27, 10);
      await pumpLists(tester);
      expect(find.text('● atualizada há 1 dia'), findsOneWidget);
    });

    testWidgets('Guia na seção mostra o endereço e os botões', (tester) async {
      final storage = await pumpLists(tester);
      storage.playlist = storage.playlist!.copyWith(epgUrl: 'http://g/e.xml');
      await pumpListsWith(tester, storage);
      await openSection(tester, 'Guia de programação');
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'http://g/e.xml');
      expect(find.text('Salvar e atualizar'), findsOneWidget);
    });

    testWidgets('Guia sem lista de canais avisa', (tester) async {
      final storage = await pumpLists(tester);
      storage.playlist = null;
      await pumpListsWith(tester, storage);
      await openSection(tester, 'Guia de programação');
      expect(
        find.text('Adicione uma lista de canais para usar o guia.'),
        findsOneWidget,
      );
    });

    testWidgets('Perfis mostra os perfis e o selo infantil', (tester) async {
      profiles = MemoryProfileStore(
        const ProfileList([
          Profile(id: kMainProfileId, name: 'Principal', avatar: 0),
          Profile(id: 'k', name: 'Bia', avatar: 2, kids: true),
        ]),
      );
      await pumpLists(tester);
      await openSection(tester, 'Perfis');
      expect(find.text('Principal'), findsOneWidget);
      expect(find.text('Bia'), findsOneWidget);
      expect(find.text('infantil'), findsOneWidget);
      expect(find.text('Gerenciar perfis'), findsOneWidget);
    });

    testWidgets('Histórico conta o Continuar', (tester) async {
      final storage = await pumpLists(tester);
      storage
        ..vod = SavedPlaylist(
          source: 'v',
          channels: const [
            Channel(
              number: 1,
              name: 'Matrix (1999)',
              url: 'http://m',
              group: 'A',
            ),
          ],
          updatedAt: DateTime(2026, 11, 26),
        )
        ..history = WatchHistory.empty.record(
          WatchEntry(
            key: 'matrix|1999',
            position: const Duration(minutes: 10),
            duration: const Duration(minutes: 120),
            updatedAt: DateTime(2026, 11, 26),
            url: 'http://m',
          ),
        );
      await pumpListsWith(tester, storage);
      await openSection(tester, 'Histórico');
      expect(find.text('1 no Continuar assistindo'), findsOneWidget);
    });

    testWidgets('Sobre mostra a versão e o aviso do TMDB', (tester) async {
      await pumpLists(tester);
      await openSection(tester, 'Sobre');
      expect(find.text('Versão $kAppVersion'), findsOneWidget);
      expect(find.textContaining('API do TMDB'), findsOneWidget);
    });

    testWidgets('celular: menu em tela cheia e seção abre por cima', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpLists(tester);
      expect(find.text('3 canais'), findsNothing);
      await openSection(tester, 'Sobre');
      expect(find.text('Versão $kAppVersion'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Versão $kAppVersion'), findsNothing);
      expect(find.text('Minhas listas'), findsOneWidget);
    });
  });

  group('Ajustes: foco nas bordas', () {
    setUp(() {
      now = DateTime(2026, 11, 26, 12);
      profiles = MemoryProfileStore();
    });

    Future<MemoryStorage> pumpGuide(WidgetTester tester) async {
      final storage = await pumpLists(tester);
      storage.playlist = storage.playlist!.copyWith(epgUrl: 'http://abc');
      await pumpListsWith(tester, storage);
      await openSection(tester, 'Guia de programação');
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      return storage;
    }

    testWidgets('↑ no campo do Guia não troca de seção', (tester) async {
      await pumpGuide(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Versão $kAppVersion'), findsNothing);
    });

    testWidgets('← no campo do Guia move o cursor', (tester) async {
      await pumpGuide(tester);
      final field = tester.widget<TextField>(find.byType(TextField));
      field.controller!.selection = const TextSelection.collapsed(offset: 10);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(field.controller!.selection.baseOffset, 9);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('↓ no último botão não cai no menu', (tester) async {
      await pumpLists(tester);
      await openSection(tester, 'Histórico');
      Focus.of(tester.element(find.text('Limpar histórico'))).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(find.textContaining('no Continuar assistindo'), findsOneWidget);
      expect(focusedLabel(), 'Limpar histórico');
    });

    testWidgets('hora de atualização no fuso local', (tester) async {
      final storage = await pumpLists(tester);
      final utc = DateTime.utc(2026, 11, 26, 12, 10);
      storage.playlist = SavedPlaylist(
        source: 'http://lista/canais.m3u',
        channels: sampleChannels,
        updatedAt: utc,
      );
      await pumpListsWith(tester, storage);
      final l = utc.toLocal();
      String two(int n) => n.toString().padLeft(2, '0');
      expect(
        find.text(
          'atualizada ${two(l.day)}/${two(l.month)} ${two(l.hour)}:${two(l.minute)}',
        ),
        findsOneWidget,
      );
    });
  });

  group('Reprodução', () {
    setUp(() {
      now = DateTime(2026, 11, 26, 12);
      profiles = MemoryProfileStore();
    });

    testWidgets('menu tem Reprodução depois do Guia', (tester) async {
      await pumpLists(tester);
      final guia = tester.getTopLeft(find.text('Guia de programação')).dy;
      final rep = tester.getTopLeft(find.text('Reprodução').first).dy;
      final perfis = tester.getTopLeft(find.text('Perfis').first).dy;
      expect(guia, lessThan(rep));
      expect(rep, lessThan(perfis));
    });

    testWidgets('Reprodução mostra os ajustes e escolher grava', (
      tester,
    ) async {
      final storage = await pumpLists(tester);
      await openSection(tester, 'Reprodução');
      for (final t in [
        'Ao vivo com baixa latência',
        'Imagem',
        'Legendas',
        'Volume equilibrado',
        'Equilibrado',
        'Agressivo',
        'Original',
        'Preencher a tela',
        'Muito grande',
        'Amarela',
        'Faixa escura',
      ]) {
        expect(find.text(t), findsWidgets, reason: t);
      }
      Future<void> pick(String t) async {
        await tester.ensureVisible(find.text(t).last);
        await tester.tap(find.text(t).last);
        await tester.pumpAndSettle();
      }

      await pick('Agressivo');
      await pick('Preencher a tela');
      await pick('Amarela');
      await pick('Faixa escura');
      await pick('Ligado');
      await pick('Software');
      expect(storage.playback.decoder, VideoDecoder.software);
      expect(storage.playback.latency, LiveLatency.aggressive);
      expect(storage.playback.fill, isTrue);
      expect(storage.playback.subColor, SubColor.yellow);
      expect(storage.playback.subBackground, SubBackground.box);
      expect(storage.playback.normalizeAudio, isTrue);
    });

    testWidgets('exemplo de legenda acompanha o tamanho', (tester) async {
      await pumpLists(tester);
      await openSection(tester, 'Reprodução');
      const sample = 'Assim fica a legenda.';
      double size() => tester.widget<Text>(find.text(sample)).style!.fontSize!;
      expect(size(), 32);
      await tester.ensureVisible(find.text('Muito grande'));
      await tester.tap(find.text('Muito grande'));
      await tester.pumpAndSettle();
      expect(size(), 54);
    });
  });
}

/// Texto do item com foco.
String focusedLabel() {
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

/// Monta Ajustes de novo com um storage já preparado.
Future<void> pumpListsWith(WidgetTester tester, MemoryStorage storage) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        profileStoreProvider.overrideWith((ref) async => profiles),
        clockProvider.overrideWithValue(() => now),
      ],
      child: const BboxApp(home: Scaffold(body: ListsScreen())),
    ),
  );
  await tester.pumpAndSettle();
}
