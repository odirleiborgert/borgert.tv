/// O que um link da lista de shows é: um vídeo/playlist do YouTube (abre no
/// app do YouTube) ou um link direto de vídeo (toca no player do app).
///
/// O player do app não toca YouTube: o YouTube pede login ("confirme que
/// você não é um robô") a quem tenta pegar o vídeo fora dos apps dele.
class ShowLink {
  const ShowLink._(this.url, {this.videoId, this.playlistId});

  /// Link original da lista.
  final String url;

  /// Vídeo do YouTube (`watch?v=…`, `youtu.be/…`, `/shorts/…`, `/live/…`).
  final String? videoId;

  /// Playlist do YouTube (`&list=…` ou `/playlist?list=…`).
  final String? playlistId;

  bool get isYoutube => videoId != null || playlistId != null;

  /// Link do YouTube que é (ou começa) uma playlist.
  bool get isPlaylist => playlistId != null;

  /// Miniatura pública do vídeo (4:3 com faixas; cortada em 16:9 some com
  /// elas). Playlist sem vídeo: sem miniatura.
  String? get thumbnail =>
      videoId == null ? null : 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg';

  /// Link limpo para o app do YouTube (mantém só o vídeo e a playlist).
  String get youtubeUrl {
    final v = videoId, l = playlistId;
    if (v == null) return 'https://www.youtube.com/playlist?list=$l';
    return 'https://www.youtube.com/watch?v=$v${l == null ? '' : '&list=$l'}';
  }

  static final _id = RegExp(r'^[A-Za-z0-9_-]{6,}$');

  static String? _valid(String? v) => v != null && _id.hasMatch(v) ? v : null;

  factory ShowLink.parse(String raw) {
    final url = raw.trim();
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      return ShowLink._(url);
    }
    final host = uri.host.toLowerCase();
    final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final list = _valid(uri.queryParameters['list']);
    if (host == 'youtu.be') {
      final v = _valid(segs.isEmpty ? null : segs.first);
      if (v != null || list != null) {
        return ShowLink._(url, videoId: v, playlistId: list);
      }
      return ShowLink._(url);
    }
    final isYt =
        host == 'youtube.com' ||
        host.endsWith('.youtube.com') ||
        host == 'youtube-nocookie.com' ||
        host.endsWith('.youtube-nocookie.com');
    if (!isYt) return ShowLink._(url);
    String? v = _valid(uri.queryParameters['v']);
    if (v == null &&
        segs.length >= 2 &&
        const {'shorts', 'live', 'embed', 'v'}.contains(segs.first)) {
      v = _valid(segs[1]);
    }
    if (v == null && list == null) return ShowLink._(url);
    return ShowLink._(url, videoId: v, playlistId: list);
  }
}
