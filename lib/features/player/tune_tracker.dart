import 'package:material_ui/material_ui.dart';

enum TuneStatus { opening, playing, failed, unsupported }

/// Texto da falha na tela do player (null enquanto abre ou toca).
String? tuneMessage(TuneStatus s) => switch (s) {
  TuneStatus.failed => 'Este canal não abriu',
  TuneStatus.unsupported => 'Canal não suportado',
  _ => null,
};

/// Estado de abertura de um canal: abrindo → tocando ou falhou.
/// Vídeo ou áudio chegando sempre vence (um erro transitório não fica na tela).
class TuneTracker extends ChangeNotifier {
  int _gen = 0;
  TuneStatus _status = TuneStatus.opening;
  TuneStatus get status => _status;

  /// Começa uma nova sintonia; devolve o id dela (para o timeout).
  int start() {
    _gen++;
    _set(TuneStatus.opening);
    return _gen;
  }

  // Quadro atrasado do canal anterior não apaga o "não suportado".
  void onVideoFrame() => _playing();
  void onAudioProgress() => _playing();

  void _playing() {
    if (_status != TuneStatus.unsupported) _set(TuneStatus.playing);
  }

  void onError() {
    if (_status == TuneStatus.opening) _set(TuneStatus.failed);
  }

  /// Vídeo protegido (DRM): nem chega a abrir; fica assim até trocar de canal.
  void onUnsupported() => _set(TuneStatus.unsupported);

  void onTimeout(int gen) {
    if (gen == _gen && _status == TuneStatus.opening) _set(TuneStatus.failed);
  }

  void _set(TuneStatus s) {
    if (_status == s) return;
    _status = s;
    notifyListeners();
  }
}
