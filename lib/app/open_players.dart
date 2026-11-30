import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Config do vídeo. No Android usa `hwdec=no` (decodificação por software):
/// o decodificador por hardware da TV Box (Formuler/Amlogic) entrega alguns
/// canais com o stride desalinhado — a imagem sai repetida/deslocada na
/// horizontal (duas/três cópias lado a lado). O `mediacodec-copy` corrige
/// parte dos canais, mas não todos; só o software acerta o stride em todos.
/// Celular e PC ficam no padrão (hardware), onde o problema não acontece.
/// O valor pode ser trocado no build com `--dart-define=HWDEC=mediacodec-copy`
/// (ou `auto-safe`) para voltar ao hardware, se o software pesar em algum
/// aparelho.
const _hwdec = String.fromEnvironment('HWDEC', defaultValue: 'no');
VideoControllerConfiguration get videoControllerConfig => Platform.isAndroid
    ? const VideoControllerConfiguration(hwdec: _hwdec)
    : const VideoControllerConfiguration();

/// Players (mpv) abertos agora. Fechar o app com um tocando derruba o
/// processo no Android: o mpv chama o Dart depois que o motor do Flutter
/// já foi desligado ("Callback invoked after it has been deleted").
/// Por isso o app libera todos antes de sair.
class OpenPlayers {
  final _open = <Object, Future<void> Function()>{};

  /// Todos os players do app.
  static final instance = OpenPlayers();

  bool get isEmpty => _open.isEmpty;

  void add(Object player, Future<void> Function() dispose) =>
      _open[player] = dispose;

  /// Libera um player (uma vez só; repetir não faz nada).
  Future<void> release(Object player) async {
    final d = _open.remove(player);
    if (d != null) await d();
  }

  /// Libera todos (um que falhe não impede os outros).
  Future<void> releaseAll() async {
    final all = _open.values.toList();
    _open.clear();
    await Future.wait([for (final d in all) d().catchError((Object _) {})]);
  }
}

const _device = MethodChannel('bbox/device');

/// Fecha o app liberando antes os players (senão o mpv derruba o processo).
/// No Android só manda o app para o fundo: a lista já carregada continua na
/// memória e abrir de novo é na hora (fechar de verdade obrigaria a carregar
/// tudo outra vez — minutos com uma lista enorme numa TV Box).
Future<void> exitApp([OpenPlayers? players]) async {
  await (players ?? OpenPlayers.instance).releaseAll();
  try {
    if (await _device.invokeMethod<bool>('moveToBack') == true) return;
  } catch (_) {
    // Fora do Android (ou canal ausente): fecha do jeito normal.
  }
  await SystemNavigator.pop();
}

/// Voltar na tela inicial (Android): libera os players e só então fecha.
/// Fechando o app de outro jeito, libera também (melhor esforço).
class ExitGuard extends StatefulWidget {
  const ExitGuard({
    super.key,
    required this.child,
    required this.navigatorKey,
    this.players,
  });
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;
  final OpenPlayers? players;

  @override
  State<ExitGuard> createState() => _ExitGuardState();
}

class _ExitGuardState extends State<ExitGuard> with WidgetsBindingObserver {
  OpenPlayers get _players => widget.players ?? OpenPlayers.instance;
  bool _exiting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    final nav = widget.navigatorKey.currentState;
    if (nav == null) return false;
    if (_exiting) return true;
    // Tela ou diálogo por cima, ou uma tela que segura o voltar (PopScope da
    // barra de abas: volta ao Início / pede o segundo voltar): o Navigator
    // cuida. Só fecha o app quando ninguém quis o voltar.
    if (await nav.maybePop()) return true;
    _exiting = true;
    await exitApp(_players);
    _exiting = false;
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) _players.releaseAll();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
