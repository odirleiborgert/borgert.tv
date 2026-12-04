import 'package:flutter/services.dart';

enum PlayerAction {
  next,
  previous,
  toggleList,
  toggleFullscreen,
  back,
  togglePause,
  play,
  pause,

  /// Só mostra os controles (Info / Menu no filme).
  showControls,
  mute,
  guide,
  seekBack,
  seekForward,
  nextEpisode,
  favorite,

  /// Informações técnicas do canal (codec, quadros perdidos, atraso).
  stats,
}

final _map = <LogicalKeyboardKey, PlayerAction>{
  LogicalKeyboardKey.arrowUp: PlayerAction.previous,
  LogicalKeyboardKey.pageUp: PlayerAction.previous,
  LogicalKeyboardKey.arrowDown: PlayerAction.next,
  LogicalKeyboardKey.pageDown: PlayerAction.next,
  // CH+ sobe o número do canal, como em qualquer TV.
  LogicalKeyboardKey.channelUp: PlayerAction.next,
  LogicalKeyboardKey.channelDown: PlayerAction.previous,
  LogicalKeyboardKey.keyL: PlayerAction.toggleList,
  LogicalKeyboardKey.keyF: PlayerAction.toggleFullscreen,
  LogicalKeyboardKey.f11: PlayerAction.toggleFullscreen,
  LogicalKeyboardKey.escape: PlayerAction.back,
  LogicalKeyboardKey.goBack: PlayerAction.back,
  LogicalKeyboardKey.browserBack: PlayerAction.back,
  LogicalKeyboardKey.space: PlayerAction.togglePause,
  LogicalKeyboardKey.mediaPlayPause: PlayerAction.togglePause,
  LogicalKeyboardKey.mediaPlay: PlayerAction.play,
  LogicalKeyboardKey.mediaPause: PlayerAction.pause,
  LogicalKeyboardKey.mediaStop: PlayerAction.pause,
  LogicalKeyboardKey.keyM: PlayerAction.mute,
  LogicalKeyboardKey.keyG: PlayerAction.guide,
  LogicalKeyboardKey.keyS: PlayerAction.favorite,
  LogicalKeyboardKey.contextMenu: PlayerAction.favorite,
  LogicalKeyboardKey.keyI: PlayerAction.stats,
  LogicalKeyboardKey.info: PlayerAction.stats,
};

/// Ação do player para uma tecla (teclado ou controle remoto), ou null.
PlayerAction? actionFor(LogicalKeyboardKey key) => _map[key];

/// Índice circular: -1 vira o último, length vira 0.
int wrapIndex(int i, int length) => ((i % length) + length) % length;

final _vodMap = <LogicalKeyboardKey, PlayerAction>{
  LogicalKeyboardKey.arrowLeft: PlayerAction.seekBack,
  LogicalKeyboardKey.mediaRewind: PlayerAction.seekBack,
  LogicalKeyboardKey.arrowRight: PlayerAction.seekForward,
  LogicalKeyboardKey.mediaFastForward: PlayerAction.seekForward,
  LogicalKeyboardKey.space: PlayerAction.togglePause,
  LogicalKeyboardKey.mediaPlayPause: PlayerAction.togglePause,
  // Controles com ▶, ❚❚ e ■ separados (■ só pausa: sair é o Voltar).
  LogicalKeyboardKey.mediaPlay: PlayerAction.play,
  LogicalKeyboardKey.mediaPause: PlayerAction.pause,
  LogicalKeyboardKey.mediaStop: PlayerAction.pause,
  LogicalKeyboardKey.info: PlayerAction.showControls,
  LogicalKeyboardKey.contextMenu: PlayerAction.showControls,
  LogicalKeyboardKey.keyF: PlayerAction.toggleFullscreen,
  LogicalKeyboardKey.f11: PlayerAction.toggleFullscreen,
  LogicalKeyboardKey.escape: PlayerAction.back,
  LogicalKeyboardKey.goBack: PlayerAction.back,
  LogicalKeyboardKey.browserBack: PlayerAction.back,
  LogicalKeyboardKey.keyM: PlayerAction.mute,
  LogicalKeyboardKey.keyN: PlayerAction.nextEpisode,
  LogicalKeyboardKey.mediaTrackNext: PlayerAction.nextEpisode,
};

/// Teclas no player de filmes e séries (setas andam no tempo, não trocam canal).
PlayerAction? actionForVod(LogicalKeyboardKey key) => _vodMap[key];

/// OK / Enter do controle, teclado ou gamepad.
bool isOkKey(LogicalKeyboardKey k) =>
    k == LogicalKeyboardKey.select ||
    k == LogicalKeyboardKey.enter ||
    k == LogicalKeyboardKey.numpadEnter ||
    k == LogicalKeyboardKey.gameButtonA;

/// Passo de avançar/voltar no filme: segurando a tecla, cresce
/// (10 s nas primeiras repetições, depois 30 s, depois 1 min).
Duration seekStepFor(int repeats) => Duration(
  seconds: repeats < 5
      ? 10
      : repeats < 15
      ? 30
      : 60,
);

/// Dígito da tecla (números do teclado, numpad e controle); senão null.
String? digitOf(LogicalKeyboardKey key) {
  const digits = [
    LogicalKeyboardKey.digit0,
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
  ];
  const numpad = [
    LogicalKeyboardKey.numpad0,
    LogicalKeyboardKey.numpad1,
    LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad3,
    LogicalKeyboardKey.numpad4,
    LogicalKeyboardKey.numpad5,
    LogicalKeyboardKey.numpad6,
    LogicalKeyboardKey.numpad7,
    LogicalKeyboardKey.numpad8,
    LogicalKeyboardKey.numpad9,
  ];
  var i = digits.indexOf(key);
  if (i < 0) i = numpad.indexOf(key);
  return i < 0 ? null : '$i';
}
