import '../../core/vod/watch_history.dart';
import 'playable.dart';

typedef RecordProgress = void Function({
  required String key,
  required Duration position,
  required Duration duration,
  required String url,
  String? seriesKey,
});

enum EndAction { none, showNext, back }

/// Decisões do player de filmes que não dependem do mpv: o que salvar,
/// o que fazer no fim e a troca única para o próximo episódio.
class VodSession {
  VodSession({required this.item, required this.record})
    : url = item.source.url;
  final Playable item;
  final RecordProgress record;

  /// Endereço da versão que está tocando (muda ao trocar de versão).
  String url;

  bool _ended = false;
  bool _handingOver = false;

  bool get ended => _ended;

  void save(Duration position, Duration duration) {
    final key = item.progressKey;
    if (key == null || duration <= Duration.zero) return;
    record(
      key: key,
      position: position,
      duration: duration,
      url: url,
      seriesKey: item.seriesKey,
    );
  }

  /// O vídeo chegou ao fim do arquivo. Fim antes da hora (rede caiu,
  /// arquivo cortado) não conta como visto.
  EndAction completed(Duration position, Duration duration) {
    if (!isWatched(position, duration)) {
      save(position, duration);
      return EndAction.none;
    }
    _ended = true;
    save(duration, duration);
    return item.next != null ? EndAction.showNext : EndAction.back;
  }

  /// Voltou a tocar depois do fim (voltou no tempo).
  void resumed() => _ended = false;

  /// Ao sair do player.
  void finish(Duration position, Duration duration) {
    if (!_ended) save(position, duration);
  }

  /// Próximo episódio; null se já está trocando, não há ou falhou.
  Future<Playable?> takeNext() async {
    if (_handingOver) return null;
    _handingOver = true;
    try {
      final next = await item.next?.call();
      if (next == null) _handingOver = false;
      return next;
    } catch (_) {
      _handingOver = false;
      return null;
    }
  }
}
