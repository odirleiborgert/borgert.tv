import 'package:flutter/services.dart';

enum PlayerAction {
  next,
  previous,
  toggleList,
  toggleFullscreen,
  back,
  togglePause,
  mute,
  guide,
  seekBack,
  seekForward,
  nextEpisode,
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
  LogicalKeyboardKey.keyM: PlayerAction.mute,
  LogicalKeyboardKey.keyG: PlayerAction.guide,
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
