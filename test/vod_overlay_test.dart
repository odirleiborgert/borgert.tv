import 'package:bbox/features/player/vod_overlay.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// O que o player recebeu dos controles.
class Calls {
  final seeks = <Duration>[];
  var plays = 0, pauses = 0, exits = 0, skips = 0, next = 0, menus = 0;
}

/// Player de mentira: guarda tocando/posição como o de verdade faria.
class _Host extends StatefulWidget {
  const _Host({
    required this.calls,
    this.skip = false,
    this.blocked = false,
    this.menuDialog = false,
  });
  final Calls calls;
  final bool skip;
  final bool blocked;
  final bool menuDialog;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool playing = true;
  bool showSubs = true;

  /// Some o botão Legendas (como ao desligar a legenda).
  void hideSubs() => setState(() => showSubs = false);
  Duration position = const Duration(minutes: 10);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: VodOverlay(
      title: 'Filme',
      position: position,
      duration: const Duration(hours: 2),
      playing: playing,
      onPlay: () => setState(() {
        widget.calls.plays++;
        playing = true;
      }),
      onPause: () => setState(() {
        widget.calls.pauses++;
        playing = false;
      }),
      onSeek: (d) {
        widget.calls.seeks.add(d);
        setState(() => position = d);
      },
      onExit: () => widget.calls.exits++,
      onNextEpisode: () => widget.calls.next++,
      skipLabel: widget.skip ? 'Pular abertura' : null,
      onSkip: () => widget.calls.skips++,
      blocked: widget.blocked,
      menus: [
        VodMenuButton(
          icon: Icons.audiotrack,
          label: 'Áudio',
          onPressed: (ctx) async {
            widget.calls.menus++;
            if (widget.menuDialog) {
              await showDialog<void>(
                context: ctx,
                builder: (c) => SimpleDialog(
                  title: const Text('Áudio'),
                  children: [
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Português'),
                    ),
                  ],
                ),
              );
            }
          },
        ),
        if (showSubs)
          VodMenuButton(
            icon: Icons.subtitles,
            label: 'Legendas',
            onPressed: (_) async {},
          ),
      ],
    ),
  );
}

Future<Calls> pump(
  WidgetTester tester, {
  bool skip = false,
  bool blocked = false,
  bool menuDialog = false,
}) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = Calls();
  await tester.pumpWidget(
    MaterialApp(
      home: _Host(
        calls: calls,
        skip: skip,
        blocked: blocked,
        menuDialog: menuDialog,
      ),
    ),
  );
  await tester.pump();
  return calls;
}

String? focused() => FocusManager.instance.primaryFocus?.debugLabel;

/// Rótulo do botão com foco (tooltip ou texto).
String? focusedTip() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return null;
  String? tip;
  ctx.visitAncestorElements((e) {
    if (e.widget is Tooltip) {
      tip = (e.widget as Tooltip).message;
      return false;
    }
    return true;
  });
  return tip;
}

Future<void> key(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await tester.pump();
}

/// Deixa a barra sumir sozinha.
Future<void> waitHide(WidgetTester tester) async {
  await tester.pump(kVodHideAfter + const Duration(milliseconds: 100));
  await tester.pump();
}

bool barVisible(WidgetTester tester) =>
    tester.state<VodOverlayState>(find.byType(VodOverlay)).visible;

void main() {
  testWidgets('abre com a barra e o foco no ⏯: OK pausa e OK continua', (
    tester,
  ) async {
    final c = await pump(tester);
    expect(barVisible(tester), isTrue);
    expect(focused(), 'vod-play');
    await key(tester, LogicalKeyboardKey.select);
    expect(c.pauses, 1);
    await key(tester, LogicalKeyboardKey.select);
    expect(c.plays, 1);
  });

  testWidgets('barra some sozinha tocando e o foco volta ao player', (
    tester,
  ) async {
    await pump(tester);
    await waitHide(tester);
    expect(barVisible(tester), isFalse);
    expect(focused(), 'vod-player');
  });

  testWidgets('barra escondida: OK pausa e mostra a barra no ⏯', (
    tester,
  ) async {
    final c = await pump(tester);
    await waitHide(tester);
    await key(tester, LogicalKeyboardKey.select);
    expect(c.pauses, 1);
    expect(barVisible(tester), isTrue);
    await tester.pump();
    expect(focused(), 'vod-play');
  });

  testWidgets('barra escondida: ← → voltam/avançam 10 s', (tester) async {
    final c = await pump(tester);
    await waitHide(tester);
    await key(tester, LogicalKeyboardKey.arrowRight);
    expect(c.seeks.last, const Duration(minutes: 10, seconds: 10));
    await tester.pump(const Duration(seconds: 2));
    await key(tester, LogicalKeyboardKey.arrowLeft);
    expect(c.seeks.last, const Duration(minutes: 10));
  });

  testWidgets('segurando →, o passo cresce e soma a partir do alvo', (
    tester,
  ) async {
    final c = await pump(tester);
    await waitHide(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    // 1 + 4 repetições de 10 s, depois 2 de 30 s.
    expect(c.seeks.last, const Duration(minutes: 10, seconds: 50 + 60));
  });

  testWidgets('barra na tela: ← → andam entre os botões e OK aciona', (
    tester,
  ) async {
    final c = await pump(tester);
    expect(focused(), 'vod-play');
    await key(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedTip(), 'Avançar 10 s');
    expect(c.seeks, isEmpty, reason: 'seta na barra não busca');
    await key(tester, LogicalKeyboardKey.select);
    expect(c.seeks.last, const Duration(minutes: 10, seconds: 10));
    await key(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedTip(), 'Áudio');
    await key(tester, LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(c.menus, 1);
  });

  testWidgets('↑ leva à linha do tempo, onde ← → buscam', (tester) async {
    final c = await pump(tester);
    await key(tester, LogicalKeyboardKey.arrowUp);
    expect(focused(), 'vod-timeline');
    await key(tester, LogicalKeyboardKey.arrowRight);
    expect(c.seeks.last, const Duration(minutes: 10, seconds: 10));
    await key(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), isNot('vod-timeline'));
  });

  testWidgets('voltar tocando esconde a barra; o segundo sai', (tester) async {
    final c = await pump(tester);
    // Voltar do Android chega como "voltar" do sistema.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(barVisible(tester), isFalse);
    expect(c.exits, 0);
    expect(focused(), 'vod-player');
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(c.exits, 1);
  });

  testWidgets('Esc do teclado faz o mesmo que voltar', (tester) async {
    final c = await pump(tester);
    await key(tester, LogicalKeyboardKey.escape);
    expect(barVisible(tester), isFalse);
    await key(tester, LogicalKeyboardKey.escape);
    expect(c.exits, 1);
  });

  testWidgets('pausado a barra não some e voltar sai', (tester) async {
    final c = await pump(tester);
    await key(tester, LogicalKeyboardKey.mediaPause);
    expect(c.pauses, 1);
    await waitHide(tester);
    expect(barVisible(tester), isTrue);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(c.exits, 1);
  });

  testWidgets('teclas de mídia separadas: ▶, ❚❚, ■ e ⏯', (tester) async {
    final c = await pump(tester);
    await waitHide(tester);
    await key(tester, LogicalKeyboardKey.mediaStop);
    expect(c.pauses, 1);
    await key(tester, LogicalKeyboardKey.mediaPlay);
    expect(c.plays, 1);
    await key(tester, LogicalKeyboardKey.mediaPlayPause);
    expect(c.pauses, 2);
    await key(tester, LogicalKeyboardKey.mediaFastForward);
    expect(c.seeks.last, const Duration(minutes: 10, seconds: 10));
  });

  testWidgets('mídia funciona com o foco num botão da barra', (tester) async {
    final c = await pump(tester);
    await key(tester, LogicalKeyboardKey.arrowRight);
    await key(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedTip(), 'Áudio');
    await key(tester, LogicalKeyboardKey.mediaPlayPause);
    expect(c.pauses, 1);
  });

  testWidgets('com um menu aberto a barra não some; fechando, o foco volta', (
    tester,
  ) async {
    await pump(tester, menuDialog: true);
    await key(tester, LogicalKeyboardKey.arrowRight);
    await key(tester, LogicalKeyboardKey.arrowRight);
    await key(tester, LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.text('Português'), findsOneWidget);
    await waitHide(tester);
    expect(barVisible(tester), isTrue);
    await tester.tap(find.text('Português'));
    await tester.pumpAndSettle();
    expect(focusedTip(), 'Áudio');
  });

  testWidgets('foco num botão de menu: a barra espera; no ⏯, some', (
    tester,
  ) async {
    await pump(tester);
    await key(tester, LogicalKeyboardKey.arrowRight);
    await key(tester, LogicalKeyboardKey.arrowRight);
    await waitHide(tester);
    expect(barVisible(tester), isTrue);
  });

  testWidgets('botão Pular na tela: OK com a barra escondida pula', (
    tester,
  ) async {
    final c = await pump(tester, skip: true);
    await waitHide(tester);
    await key(tester, LogicalKeyboardKey.select);
    expect(c.skips, 1);
    expect(c.pauses, 0);
  });

  testWidgets('bloqueado (aviso do próximo episódio) ignora as teclas', (
    tester,
  ) async {
    final c = await pump(tester, blocked: true);
    await key(tester, LogicalKeyboardKey.select);
    await key(tester, LogicalKeyboardKey.arrowRight);
    expect(c.pauses, 0);
    expect(c.seeks, isEmpty);
  });

  testWidgets('botão focado some: o foco volta e o controle segue vivo', (
    tester,
  ) async {
    final c = await pump(tester);
    for (var i = 0; i < 3; i++) {
      await key(tester, LogicalKeyboardKey.arrowRight);
    }
    expect(focusedTip(), 'Legendas');
    tester.state<_HostState>(find.byType(_Host)).hideSubs();
    await tester.pump();
    await tester.pump();
    // O foco volta a um botão da barra (o anterior) e as teclas seguem.
    expect(FocusManager.instance.primaryFocus, isNot(isA<FocusScopeNode>()));
    expect(focusedTip(), 'Áudio');
    await key(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedTip(), 'Avançar 10 s');
    await key(tester, LogicalKeyboardKey.select);
    expect(c.seeks.last, const Duration(minutes: 10, seconds: 10));
  });
}
