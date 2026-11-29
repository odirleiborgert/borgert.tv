import 'package:bbox/features/player/player_keys.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mapeamento de teclas', () {
    final expected = {
      LogicalKeyboardKey.arrowUp: PlayerAction.previous,
      LogicalKeyboardKey.pageUp: PlayerAction.previous,
      LogicalKeyboardKey.arrowDown: PlayerAction.next,
      LogicalKeyboardKey.pageDown: PlayerAction.next,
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
    expected.forEach(
      (key, action) => expect(actionFor(key), action, reason: '$key'),
    );
  });

  test('tecla sem ação → null', () {
    expect(actionFor(LogicalKeyboardKey.keyA), isNull);
  });

  test('wrapIndex é circular', () {
    expect(wrapIndex(-1, 5), 4);
    expect(wrapIndex(5, 5), 0);
    expect(wrapIndex(2, 5), 2);
  });

  test('modo filme: setas e mídia', () {
    expect(actionForVod(LogicalKeyboardKey.arrowLeft), PlayerAction.seekBack);
    expect(actionForVod(LogicalKeyboardKey.mediaRewind), PlayerAction.seekBack);
    expect(
      actionForVod(LogicalKeyboardKey.arrowRight),
      PlayerAction.seekForward,
    );
    expect(
      actionForVod(LogicalKeyboardKey.mediaFastForward),
      PlayerAction.seekForward,
    );
    expect(actionForVod(LogicalKeyboardKey.space), PlayerAction.togglePause);
    expect(actionForVod(LogicalKeyboardKey.escape), PlayerAction.back);
    expect(
      actionForVod(LogicalKeyboardKey.keyF),
      PlayerAction.toggleFullscreen,
    );
    expect(
      actionForVod(LogicalKeyboardKey.arrowUp),
      isNull,
      reason: 'não troca canal em filme',
    );
    expect(actionForVod(LogicalKeyboardKey.pageDown), isNull);
  });

  test('teclas de mídia separadas do controle (▶, ❚❚, ■, Info)', () {
    expect(actionForVod(LogicalKeyboardKey.mediaPlay), PlayerAction.play);
    expect(actionForVod(LogicalKeyboardKey.mediaPause), PlayerAction.pause);
    expect(actionForVod(LogicalKeyboardKey.mediaStop), PlayerAction.pause);
    expect(actionForVod(LogicalKeyboardKey.info), PlayerAction.showControls);
    expect(
      actionForVod(LogicalKeyboardKey.contextMenu),
      PlayerAction.showControls,
    );
    expect(actionFor(LogicalKeyboardKey.mediaPlay), PlayerAction.play);
    expect(actionFor(LogicalKeyboardKey.mediaPause), PlayerAction.pause);
    expect(actionFor(LogicalKeyboardKey.mediaStop), PlayerAction.pause);
  });

  test('passo do avançar segurando a tecla cresce', () {
    expect(seekStepFor(0), const Duration(seconds: 10));
    expect(seekStepFor(4), const Duration(seconds: 10));
    expect(seekStepFor(5), const Duration(seconds: 30));
    expect(seekStepFor(15), const Duration(seconds: 60));
  });

  test('modo filme: N vai para o próximo episódio', () {
    expect(actionForVod(LogicalKeyboardKey.keyN), PlayerAction.nextEpisode);
  });

  test('canais: S e menu favoritam; dígitos do teclado e numpad', () {
    expect(actionFor(LogicalKeyboardKey.keyS), PlayerAction.favorite);
    expect(actionFor(LogicalKeyboardKey.contextMenu), PlayerAction.favorite);
    expect(digitOf(LogicalKeyboardKey.digit7), '7');
    expect(digitOf(LogicalKeyboardKey.numpad0), '0');
    expect(digitOf(LogicalKeyboardKey.keyA), isNull);
  });
}
