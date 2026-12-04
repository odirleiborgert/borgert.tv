import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/playback_prefs.dart';

/// Config do vídeo no Android.
///
/// Hardware (padrão): o chip de vídeo decodifica e desenha direto na tela
/// (`vo=mediacodec_embed`, sem copiar o quadro de volta). Medido na Falcon
/// Prime: HEVC 1080p com ~1 quadro perdido e CPU ~100% (de 400%).
///
/// Não usar `mediacodec-copy`: na cópia de volta o HEVC sai com o stride
/// desalinhado (imagem repetida lado a lado) e a cópia pesa tanto que o
/// 1080p perde centenas de quadros.
///
/// Software (`hwdec=no`): funciona em qualquer aparelho, mas HEVC na TV Box
/// passa de 290% de CPU e perde mais da metade dos quadros (vídeo engasgando).
/// Fica nos Ajustes para aparelho cujo chip não se der bem com o hardware.
///
/// Celular e PC ficam no padrão do media_kit.
VideoControllerConfiguration videoControllerConfig(VideoDecoder decoder) =>
    !Platform.isAndroid
    ? const VideoControllerConfiguration()
    : decoder == VideoDecoder.software
    ? const VideoControllerConfiguration(hwdec: 'no')
    : const VideoControllerConfiguration(
        vo: 'mediacodec_embed',
        hwdec: 'mediacodec',
      );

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

int _videosOnScreen = 0;

/// Vídeo na tela (Android): esconde também a barra de status; ao sair do
/// último player ela volta. Os botões do rodapé ficam sempre escondidos.
void videoOnScreen(bool on) {
  _videosOnScreen = (_videosOnScreen + (on ? 1 : -1)).clamp(0, 1 << 20);
  _device
      .invokeMethod<void>('videoFullscreen', _videosOnScreen > 0)
      .catchError((_) {}); // fora do Android não há canal
}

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
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    WidgetsBinding.instance.removeObserver(this);
    _rootFocus.dispose();
    super.dispose();
  }

  static final _backKeys = {
    LogicalKeyboardKey.goBack,
    LogicalKeyboardKey.escape,
    LogicalKeyboardKey.browserBack,
  };

  /// Acima de tudo: só recebe as teclas que nenhuma tela tratou.
  final _rootFocus = FocusNode(
    debugLabel: 'exit-guard',
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// O último voltar pressionado foi tratado por uma tela (ex.: o player
  /// fechou, a lista de canais voltou às categorias).
  bool _backDownHandled = false;

  /// Android: um toque no voltar chega como tecla pressionada e, se a tecla
  /// solta não for tratada, vira também um "voltar do sistema" (popRoute).
  /// Quando a tela já tratou a pressionada, a solta também conta como
  /// tratada — senão o mesmo toque voltava duas vezes (fechava o player e
  /// ainda levava a barra de abas ao Início).
  bool _onHardwareKey(KeyEvent e) {
    if (!_backKeys.contains(e.logicalKey)) return false;
    if (e is KeyDownEvent) {
      // Tratada até prova do contrário: o Focus da raiz desfaz se a tecla
      // chegar até ele. Sem foco em nenhuma tela, ninguém trata.
      final focus = FocusManager.instance.primaryFocus;
      _backDownHandled =
          focus != null &&
          (focus == _rootFocus || focus.ancestors.contains(_rootFocus));
      return false;
    }
    if (e is KeyUpEvent && _backDownHandled) {
      _backDownHandled = false;
      return true;
    }
    return false;
  }

  KeyEventResult _onUnhandledKey(FocusNode _, KeyEvent e) {
    if (e is KeyDownEvent && _backKeys.contains(e.logicalKey)) {
      _backDownHandled = false;
    }
    return KeyEventResult.ignored;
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
  Widget build(BuildContext context) => Focus(
    focusNode: _rootFocus,
    onKeyEvent: _onUnhandledKey,
    child: widget.child,
  );
}
