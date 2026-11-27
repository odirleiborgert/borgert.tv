import 'package:media_kit_video/media_kit_video.dart';

/// Tela cheia da janela (Windows): F11 para o app inteiro e o modo tela
/// cheia do player dividem a mesma janela. Ela fica em tela cheia enquanto
/// qualquer um dos dois pedir.
class WindowFullscreen {
  WindowFullscreen._();

  /// Ligada pelo F11.
  static bool app = false;
  static bool _player = false;

  static Future<void> Function(bool on) _native = _defaultNative;

  static Future<void> _defaultNative(bool on) =>
      on ? defaultEnterNativeFullscreen() : defaultExitNativeFullscreen();

  /// Testes: zera o estado e troca a chamada nativa.
  static void reset({Future<void> Function(bool on)? native}) {
    app = false;
    _player = false;
    _native = native ?? _defaultNative;
  }

  static Future<void> _apply() async {
    try {
      await _native(app || _player);
    } catch (_) {
      // Plataforma sem tela cheia de janela (celular, TV): nada a fazer.
    }
  }

  /// F11.
  static Future<void> toggleApp() {
    app = !app;
    return _apply();
  }

  /// Botão/tecla F do player.
  static Future<void> player(bool on) {
    _player = on;
    return _apply();
  }
}
