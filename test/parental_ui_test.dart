import 'package:bbox/app/home_gate.dart';
import 'package:bbox/app/profile_providers.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/app/vod_providers.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/parental.dart';
import 'package:bbox/core/profiles.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/lists/lists_screen.dart';
import 'package:bbox/features/live/live_preview.dart';
import 'package:bbox/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const channels = [
  Channel(number: 1, name: 'ESPN', url: 'http://espn', group: 'Esportes'),
  Channel(number: 2, name: 'Hot TV', url: 'http://hot', group: 'Adultos'),
  Channel(number: 3, name: 'Gloob', url: 'http://gloob', group: 'Infantil'),
];

const kidsList = ProfileList([
  Profile(id: kMainProfileId, name: 'Principal', avatar: 0),
  Profile(id: 'k', name: 'Bia', avatar: 1, kids: true),
]);

late MemoryStorage storage;
late MemoryProfileStore store;

Future<void> pumpApp(
  WidgetTester tester, {
  Widget home = const HomeGate(),
  String? pin,
  ProfileList profiles = ProfileList.initial,
}) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  storage = MemoryStorage()
    ..playlist = SavedPlaylist(
      source: 'http://l',
      channels: channels,
      updatedAt: DateTime(2026),
    );
  if (pin != null) storage.parental = ParentalSettings.off.withPin(pin);
  store = MemoryProfileStore(profiles);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        profileStoreProvider.overrideWith((ref) async => store),
        tmdbTokenProvider.overrideWithValue(''),
        // Tela larga mostra a prévia do Ao vivo: sem mpv nos testes.
        livePreviewVideoProvider.overrideWithValue((c, _) => const SizedBox()),
      ],
      child: BboxApp(home: home),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> typePin(WidgetTester tester, String label, String pin) async {
  await tester.enterText(find.widgetWithText(TextField, label), pin);
  await tester.pump();
}

Future<void> confirm(WidgetTester tester) async {
  await tester.tap(find.text('Confirmar'));
  await tester.pumpAndSettle();
}

const lists = Scaffold(body: ListsScreen());

Future<void> openParental(WidgetTester tester) async {
  await tester.tap(find.text('Controle parental').first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('ligar cria senha e mostra categorias ocultas', (tester) async {
    await pumpApp(tester, home: lists);
    await openParental(tester);
    await tester.ensureVisible(find.text('Ligar'));
    await tester.tap(find.text('Ligar'));
    await tester.pumpAndSettle();
    await typePin(tester, 'Nova senha', '1234');
    await typePin(tester, 'Confirme a senha', '1234');
    final f = tester.widget<TextField>(
      find.widgetWithText(TextField, 'Nova senha'),
    );
    expect(f.obscureText, isTrue);
    await confirm(tester);
    expect(storage.parental.check('1234'), isTrue);
    expect(find.text('1 categoria oculta'), findsOneWidget);
    expect(find.text('Adultos'), findsOneWidget);
    expect(find.text('Mostrar conteúdo adulto'), findsOneWidget);
  });

  testWidgets('senhas diferentes avisam', (tester) async {
    await pumpApp(tester, home: lists);
    await openParental(tester);
    await tester.ensureVisible(find.text('Ligar'));
    await tester.tap(find.text('Ligar'));
    await tester.pumpAndSettle();
    await typePin(tester, 'Nova senha', '1234');
    await typePin(tester, 'Confirme a senha', '4321');
    await confirm(tester);
    expect(find.text('As senhas não conferem'), findsOneWidget);
    expect(storage.parental.enabled, isFalse);
  });

  testWidgets('mostrar conteúdo adulto pede senha', (tester) async {
    await pumpApp(tester, home: lists, pin: '1234');
    await openParental(tester);
    await tester.ensureVisible(find.text('Mostrar conteúdo adulto'));
    await tester.tap(find.text('Mostrar conteúdo adulto'));
    await tester.pumpAndSettle();
    await typePin(tester, 'Digite a senha', '0000');
    await confirm(tester);
    expect(find.text('Senha incorreta'), findsOneWidget);
    expect(find.text('Mostrar conteúdo adulto'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mostrar conteúdo adulto'));
    await tester.pumpAndSettle();
    await typePin(tester, 'Digite a senha', '1234');
    await confirm(tester);
    expect(find.text('Esconder conteúdo adulto'), findsOneWidget);
  });

  testWidgets('desligar pede a senha', (tester) async {
    await pumpApp(tester, home: lists, pin: '1234');
    await openParental(tester);
    await tester.ensureVisible(find.text('Desligar'));
    await tester.tap(find.text('Desligar'));
    await tester.pumpAndSettle();
    await typePin(tester, 'Digite a senha', '1234');
    await confirm(tester);
    expect(storage.parental.enabled, isFalse);
    expect(find.text('Ligar'), findsOneWidget);
  });

  testWidgets('Ao vivo esconde categoria adulta e número direto avisa', (
    tester,
  ) async {
    await pumpApp(tester, pin: '1234');
    expect(find.text('ESPN'), findsWidgets);
    expect(find.text('Hot TV'), findsNothing);
    expect(find.text('Adultos'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Canal 2 não existe'), findsOneWidget);
  });

  testWidgets('perfil infantil: sem aba Listas e Trocar perfil pede senha', (
    tester,
  ) async {
    await pumpApp(tester, pin: '1234', profiles: kidsList);
    await tester.tap(find.text('Bia'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Ajustes'), findsNothing);
    expect(find.text('Gloob'), findsWidgets);
    expect(find.text('ESPN'), findsNothing);
    await tester.tap(find.byTooltip('Trocar perfil'));
    await tester.pumpAndSettle();
    await typePin(tester, 'Digite a senha', '0000');
    await confirm(tester);
    expect(find.text('Quem está assistindo?'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Trocar perfil'));
    await tester.pumpAndSettle();
    await typePin(tester, 'Digite a senha', '1234');
    await confirm(tester);
    expect(find.text('Quem está assistindo?'), findsOneWidget);
  });

  testWidgets('diálogo de perfil marca Perfil infantil', (tester) async {
    await pumpApp(tester, home: lists);
    await tester.tap(find.text('Perfis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gerenciar perfis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adicionar perfil'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nome'), 'Caio');
    await tester.pump();
    await tester.tap(find.text('Perfil infantil'));
    await tester.pump();
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(store.list.profiles.last.name, 'Caio');
    expect(store.list.profiles.last.kids, isTrue);
  });

  testWidgets('Gerenciar perfis pede senha quando há senha', (tester) async {
    await pumpApp(tester, pin: '1234', profiles: kidsList);
    await tester.tap(find.text('Gerenciar perfis'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Digite a senha'), findsOneWidget);
    await typePin(tester, 'Digite a senha', '0000');
    await confirm(tester);
    expect(find.text('Adicionar perfil'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gerenciar perfis'));
    await tester.pumpAndSettle();
    await typePin(tester, 'Digite a senha', '1234');
    await confirm(tester);
    expect(find.text('Adicionar perfil'), findsOneWidget);
  });

  testWidgets('criar senha: OK no primeiro campo vai para o segundo', (
    tester,
  ) async {
    await pumpApp(tester, home: lists);
    await openParental(tester);
    await tester.ensureVisible(find.text('Ligar'));
    await tester.tap(find.text('Ligar'));
    await tester.pumpAndSettle();
    await typePin(tester, 'Nova senha', '1234');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(find.text('As senhas não conferem'), findsNothing);
    final second = tester.widget<EditableText>(
      find.descendant(
        of: find.widgetWithText(TextField, 'Confirme a senha'),
        matching: find.byType(EditableText),
      ),
    );
    expect(second.focusNode.hasFocus, isTrue);
  });
}
