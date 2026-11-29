import 'package:bbox/app/home_gate.dart';
import 'package:bbox/app/profile_providers.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/core/profiles.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/profiles/profiles_manage_screen.dart';
import 'package:bbox/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

Future<MemoryProfileStore> pumpApp(
  WidgetTester tester, {
  ProfileList profiles = ProfileList.initial,
  Widget home = const HomeGate(),
}) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MemoryProfileStore(profiles);
  final storage = MemoryStorage()
    ..playlist = SavedPlaylist(
      source: 'http://l',
      channels: sampleChannels,
      updatedAt: DateTime(2026),
    );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        profileStoreProvider.overrideWith((ref) async => store),
        tmdbTokenProvider.overrideWithValue(''),
      ],
      child: BboxApp(home: home),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

ProfileList two() => ProfileList.initial.add('Bia', 3)!;

ProviderContainer container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(BboxApp)));

void main() {
  testWidgets('1 perfil: abre direto nas abas', (tester) async {
    await pumpApp(tester);
    expect(find.text('Quem está assistindo?'), findsNothing);
    expect(find.text('Ao vivo'), findsWidgets);
    expect(find.byTooltip('Trocar perfil'), findsNothing);
  });

  testWidgets(
    '2 perfis: pergunta quem está assistindo; Enter escolhe o focado',
    (tester) async {
      await pumpApp(tester, profiles: two());
      expect(find.text('Quem está assistindo?'), findsOneWidget);
      expect(find.text('Bia'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Quem está assistindo?'), findsNothing);
      final bia = container(tester).read(profilesProvider).value!.profiles.last;
      expect(container(tester).read(activeProfileProvider), bia.id);
    },
  );

  testWidgets('na pergunta, só sai apertando voltar duas vezes', (
    tester,
  ) async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('bbox/device'),
          (c) async => null,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (c) async {
          calls.add(c.method);
          return null;
        });
    await pumpApp(tester, profiles: two());
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Aperte voltar de novo para sair'), findsOneWidget);
    expect(find.text('Quem está assistindo?'), findsOneWidget);
    expect(calls, isNot(contains('SystemNavigator.pop')));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(calls, contains('SystemNavigator.pop'));
  });

  testWidgets('listas já carregam enquanto a pessoa escolhe o perfil', (
    tester,
  ) async {
    await pumpApp(tester, profiles: two());
    expect(find.text('Quem está assistindo?'), findsOneWidget);
    // Já carregado (ler agora não dispara a carga: senão viria "carregando").
    expect(container(tester).read(rawVodCatalogProvider).hasValue, isTrue);
    expect(container(tester).read(playlistProvider).hasValue, isTrue);
  });

  testWidgets('criar o 2º perfil de dentro do app continua no perfil atual', (
    tester,
  ) async {
    await pumpApp(tester);
    await container(tester).read(profilesProvider.notifier).add('Bia', 3);
    await tester.pumpAndSettle();
    expect(find.text('Quem está assistindo?'), findsNothing);
    expect(container(tester).read(activeProfileProvider), kMainProfileId);
    expect(find.byTooltip('Trocar perfil'), findsOneWidget);
  });

  testWidgets('avatar Trocar perfil volta à pergunta', (tester) async {
    await pumpApp(tester, profiles: two());
    await tester.tap(find.text('Principal'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Trocar perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Quem está assistindo?'), findsOneWidget);
  });

  testWidgets('gerenciar: adicionar, renomear e apagar com confirmação', (
    tester,
  ) async {
    final store = await pumpApp(tester, profiles: two());
    await tester.tap(find.text('Gerenciar perfis'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Adicionar perfil'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Caio');
    await tester.pump();
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(store.list.profiles.map((p) => p.name), [
      'Principal',
      'Bia',
      'Caio',
    ]);

    await tester.tap(find.text('Caio'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Caio R.');
    await tester.pump();
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(store.list.profiles.last.name, 'Caio R.');

    final caio = store.list.profiles.last.id;
    await tester.tap(find.byTooltip('Apagar perfil').last);
    await tester.pumpAndSettle();
    expect(find.text('Apagar o perfil "Caio R."?'), findsOneWidget);
    await tester.tap(find.text('Apagar'));
    await tester.pumpAndSettle();
    expect(store.list.profiles.map((p) => p.name), ['Principal', 'Bia']);
    expect(store.deleted, [caio]);
  });

  testWidgets('não deixa apagar o último perfil', (tester) async {
    await pumpApp(tester, home: const ProfilesManageScreen());
    expect(find.text('Principal'), findsOneWidget);
    expect(find.byTooltip('Apagar perfil'), findsNothing);
  });

  testWidgets('aba Ajustes tem Perfis', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Perfis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gerenciar perfis'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfilesManageScreen), findsOneWidget);
    expect(find.text('Adicionar perfil'), findsOneWidget);
  });
}
