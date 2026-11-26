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
    expected.forEach((key, action) => expect(actionFor(key), action, reason: '$key'));
  });

  test('tecla sem ação → null', () {
    expect(actionFor(LogicalKeyboardKey.keyA), isNull);
  });

  test('wrapIndex é circular', () {
    expect(wrapIndex(-1, 5), 4);
    expect(wrapIndex(5, 5), 0);
    expect(wrapIndex(2, 5), 2);
  });
}
