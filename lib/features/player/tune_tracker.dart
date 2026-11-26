import 'package:material_ui/material_ui.dart';

enum TuneStatus { opening, playing, failed }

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

  void onVideoFrame() => _set(TuneStatus.playing);
  void onAudioProgress() => _set(TuneStatus.playing);

  void onError() {
    if (_status == TuneStatus.opening) _set(TuneStatus.failed);
  }

  void onTimeout(int gen) {
    if (gen == _gen && _status == TuneStatus.opening) _set(TuneStatus.failed);
  }

  void _set(TuneStatus s) {
    if (_status == s) return;
    _status = s;
    notifyListeners();
  }
}
