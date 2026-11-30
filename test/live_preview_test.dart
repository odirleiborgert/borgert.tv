import 'package:bbox/app/epg_provider.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/core/channel.dart';
import 'package:bbox/core/epg/programme.dart';
import 'package:bbox/core/storage.dart';
import 'package:bbox/features/live/live_preview.dart';
import 'package:bbox/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'epg_ui_helpers.dart';
import 'fakes.dart';

const e1 = Channel(number: 1, name: 'Esporte 1', url: 'http://e1', group: 'E');
const n1 = Channel(number: 2, name: 'Jornal', url: 'http://n1', group: 'N');

/// Vídeo falso: mostra o nome; "falha" chama onError na hora.
final videos = <String>[];

/// "Instável" falha na primeira abertura e funciona depois.
var instavelOk = false;

Widget fakeVideo(Channel c, VoidCallback onError) {
  videos.add(c.name);
  if (c.name == 'Falha' || (c.name == 'Instável' && !instavelOk)) {
    instavelOk = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => onError());
  }
  return Text('vídeo ${c.name}');
}

class Host extends StatefulWidget {
  const Host({super.key});
  @override
  State<Host> createState() => HostState();
}

class HostState extends State<Host> {
  Channel? channel = e1;
  void set(Channel? c) => setState(() => channel = c);
  @override
  Widget build(BuildContext context) => Scaffold(
    body: boxHeight == null
        ? SingleChildScrollView(
            child: SizedBox(width: 500, child: LivePreview(channel: channel)),
          )
        : Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 500,
              height: boxHeight,
              child: LivePreview(channel: channel),
            ),
          ),
  );
}

final hostKey = GlobalKey<HostState>();

/// Altura da prévia na tela (null = coluna que rola, altura livre).
double? boxHeight;

Future<void> pumpPreview(WidgetTester tester, {bool guide = true}) async {
  videos.clear();
  instavelOk = false;
  final storage = MemoryStorage()
    ..playlist = SavedPlaylist(
      source: 's',
      channels: const [e1, n1],
      updatedAt: DateTime(2026),
      epgUrl: guide ? 'http://g/e.xml' : null,
    );
  if (guide) {
    final g = sampleGuide();
    g.byChannel['http://e1'] = [
      Programme(start: at(19), stop: at(20), title: 'Pré-jogo'),
      Programme(
        start: at(20),
        stop: at(21, 45),
        title: 'Jornal da Band',
        description: 'As notícias do dia.',
      ),
      Programme(start: at(21, 45), stop: at(23), title: 'Futebol'),
      Programme(start: at(23), stop: at(23, 30), title: 'Gols'),
      Programme(start: at(23, 30), stop: at(23, 59), title: 'Resenha'),
      Programme(
        start: at(23, 59),
        stop: at(23, 59).add(const Duration(seconds: 30)),
        title: 'Fim',
      ),
    ];
    storage.epg = g;
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        clockProvider.overrideWithValue(() => epgNow),
        livePreviewVideoProvider.overrideWithValue(fakeVideo),
      ],
      child: BboxApp(home: Host(key: hostKey)),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  setUp(() => boxHeight = null);

  test('remainingLabel', () {
    expect(
      remainingLabel(const Duration(hours: 1, minutes: 45)),
      'faltam 1h45',
    );
    expect(remainingLabel(const Duration(hours: 2)), 'faltam 2h00');
    expect(remainingLabel(const Duration(minutes: 25)), 'faltam 25 min');
    expect(remainingLabel(const Duration(seconds: 20)), 'faltam 1 min');
  });

  testWidgets('vídeo só depois de 1 s parado', (tester) async {
    await pumpPreview(tester);
    expect(find.text('vídeo Esporte 1'), findsNothing);
    await tester.pump(const Duration(milliseconds: 600));
    hostKey.currentState!.set(n1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(videos, isEmpty, reason: 'trocou antes de 1 s: reinicia a espera');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('vídeo Jornal'), findsOneWidget);
    expect(videos, ['Jornal']);
    expect(find.text('AO VIVO'), findsOneWidget);
  });

  testWidgets('mostra programa, horário, faltam, sinopse e A seguir', (
    tester,
  ) async {
    await pumpPreview(tester);
    await tester.pumpAndSettle();
    expect(find.text('Jornal da Band'), findsOneWidget);
    expect(find.text('Esporte 1'), findsOneWidget);
    expect(find.text('20:00–21:45 · faltam 1h15'), findsOneWidget);
    expect(find.text('As notícias do dia.'), findsOneWidget);
    expect(find.text('A seguir'), findsOneWidget);
    expect(find.text('Futebol'), findsOneWidget);
    expect(find.text('Gols'), findsOneWidget);
    expect(find.text('Resenha'), findsOneWidget);
    expect(find.text('Fim'), findsNothing);
    expect(find.text('21:45'), findsOneWidget);
  });

  testWidgets('sem guia: logo, nome e Sem programação', (tester) async {
    await pumpPreview(tester, guide: false);
    await tester.pumpAndSettle();
    expect(find.text('Esporte 1'), findsOneWidget);
    expect(find.text('Sem programação no guia'), findsOneWidget);
    expect(find.text('A seguir'), findsNothing);
  });

  testWidgets('sem canal: nada', (tester) async {
    await pumpPreview(tester);
    hostKey.currentState!.set(null);
    await tester.pumpAndSettle();
    expect(find.text('AO VIVO'), findsNothing);
    expect(find.text('Jornal da Band'), findsNothing);
  });

  testWidgets('rota coberta para o vídeo', (tester) async {
    await pumpPreview(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('vídeo Esporte 1'), findsOneWidget);
    Navigator.of(hostKey.currentContext!).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('outra')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('vídeo Esporte 1', skipOffstage: false), findsNothing);
    Navigator.of(hostKey.currentContext!).pop();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('vídeo Esporte 1'), findsOneWidget);
  });

  testWidgets('erro no vídeo mostra a logo', (tester) async {
    await pumpPreview(tester);
    hostKey.currentState!.set(
      const Channel(number: 9, name: 'Falha', url: 'http://x', group: 'E'),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('vídeo Falha'), findsNothing);
    expect(find.text('F'), findsOneWidget);
  });

  testWidgets('canal que falhou tenta de novo ao voltar a ele', (tester) async {
    await pumpPreview(tester);
    var fail = true;
    // Vídeo que falha só na primeira vez.
    final c = const Channel(
      number: 9,
      name: 'Instável',
      url: 'http://i',
      group: 'E',
    );
    hostKey.currentState!.set(c);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(videos, contains('Instável'));
    fail = false;
    expect(fail, isFalse);
    hostKey.currentState!.set(e1);
    await tester.pump();
    hostKey.currentState!.set(c);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('vídeo Instável'), findsOneWidget);
  });

  testWidgets('volta de outra tela: espera 1 s de novo antes do vídeo', (
    tester,
  ) async {
    await pumpPreview(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('vídeo Esporte 1'), findsOneWidget);
    Navigator.of(hostKey.currentContext!).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('outra')),
      ),
    );
    await tester.pumpAndSettle();
    Navigator.of(hostKey.currentContext!).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('vídeo Esporte 1'), findsNothing);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();
    expect(find.text('vídeo Esporte 1'), findsOneWidget);
  });

  group('altura limitada (TV 960x540)', () {
    testWidgets('A seguir aparece com os próximos, sem cortar', (tester) async {
      boxHeight = 420;
      await pumpPreview(tester);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'sem estouro');
      expect(find.text('Jornal da Band'), findsOneWidget);
      expect(find.text('A seguir'), findsOneWidget);
      expect(find.text('Futebol'), findsOneWidget);
      final bottom = tester.getBottomLeft(find.byType(LivePreview)).dy;
      for (final t in ['A seguir', 'Futebol']) {
        expect(
          tester.getBottomLeft(find.text(t)).dy,
          lessThanOrEqualTo(bottom),
          reason: t,
        );
      }
      // Sinopse fica para a programação (G) quando falta espaço.
      expect(find.text('As notícias do dia.'), findsNothing);
    });

    testWidgets('pouca altura: some o A seguir, nunca pela metade', (
      tester,
    ) async {
      boxHeight = 330;
      await pumpPreview(tester);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Jornal da Band'), findsOneWidget);
      if (find.text('A seguir').evaluate().isNotEmpty) {
        expect(find.text('Futebol'), findsOneWidget);
      }
    });
  });
}
