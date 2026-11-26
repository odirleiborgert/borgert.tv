import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../app/brand.dart';
import '../../core/vod/vod_catalog.dart';
import 'player_key_scope.dart';
import 'player_keys.dart';
import 'tune_tracker.dart';
import 'vod_controls.dart';

/// Algo tocável de filmes e séries.
class Playable {
  const Playable({
    required this.title,
    this.subtitle,
    required this.source,
    this.progressKey,
    this.seriesKey,
    this.startAt = Duration.zero,
    this.next,
  });
  final String title;
  final String? subtitle;
  final VodSource source;

  /// Chave do filme/episódio para salvar o progresso (null = não salva).
  final String? progressKey;
  final String? seriesKey;

  /// Onde começar (Continuar).
  final Duration startAt;

  /// Próximo episódio (montado só quando for preciso).
  final Future<Playable?> Function()? next;
}

Future<void> openVodPlayer(BuildContext context, Playable item) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => VodPlayerScreen(item: item)));

/// Como abrir o player (substituível nos testes, onde o mpv não carrega).
final playVodProvider = Provider<Future<void> Function(BuildContext, Playable)>(
  (ref) => openVodPlayer,
);

const _seekStep = Duration(seconds: 10);
const _openTimeout = Duration(seconds: 20);
const _hideAfter = Duration(seconds: 4);

/// Player de filmes e episódios: barra de tempo, ±10 s, áudio e legendas.
class VodPlayerScreen extends StatefulWidget {
  const VodPlayerScreen({super.key, required this.item});
  final Playable item;

  @override
  State<VodPlayerScreen> createState() => _VodPlayerScreenState();
}

class _VodPlayerScreenState extends State<VodPlayerScreen> {
  late final Player _player = Player();
  late final VideoController _video = VideoController(_player);
  final _keys = FocusNode(debugLabel: 'vod-keys');
  final _tracker = TuneTracker();
  final List<StreamSubscription<Object?>> _subs = [];

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Tracks _tracks = const Tracks();
  bool _playing = false;
  bool _showControls = true;
  bool _fullscreen = false;
  bool _muted = false;
  Timer? _hideTimer;
  Timer? _openTimer;

  @override
  void initState() {
    super.initState();
    _tracker.addListener(_onTracker);
    final s = _player.stream;
    _subs
      ..add(
        s.width.listen((w) {
          if ((w ?? 0) > 0) _tracker.onVideoFrame();
        }),
      )
      ..add(
        s.position.listen((p) {
          if (p > Duration.zero) _tracker.onAudioProgress();
          if (mounted) setState(() => _position = p);
        }),
      )
      ..add(
        s.duration.listen((d) {
          if (mounted) setState(() => _duration = d);
        }),
      )
      ..add(
        s.tracks.listen((t) {
          if (mounted) setState(() => _tracks = t);
        }),
      )
      ..add(
        s.playing.listen((p) {
          if (!mounted) return;
          setState(() => _playing = p);
          if (!p) _show(stay: true);
        }),
      )
      ..add(s.error.listen((_) => _tracker.onError()));

    final gen = _tracker.start();
    _openTimer = Timer(_openTimeout, () => _tracker.onTimeout(gen));
    final src = widget.item.source;
    final headers = <String, String>{
      if (src.userAgent != null) 'User-Agent': src.userAgent!,
      if (src.referrer != null) 'Referer': src.referrer!,
    };
    _player
        .open(Media(src.url, httpHeaders: headers.isEmpty ? null : headers))
        .catchError((Object _) => _tracker.onError());
    _show();
  }

  void _onTracker() {
    if (_tracker.status != TuneStatus.opening) _openTimer?.cancel();
    if (mounted) setState(() {});
  }

  /// Mostra os controles; somem sozinhos enquanto toca.
  void _show({bool stay = false}) {
    _hideTimer?.cancel();
    if (mounted) setState(() => _showControls = true);
    if (!stay) {
      _hideTimer = Timer(_hideAfter, () {
        if (mounted && _playing) setState(() => _showControls = false);
      });
    }
  }

  void _seekBy(Duration delta) {
    var target = _position + delta;
    if (target < Duration.zero) target = Duration.zero;
    if (_duration > Duration.zero && target > _duration) target = _duration;
    _player.seek(target);
    _show();
  }

  Future<void> _setFullscreen(bool value) async {
    if (value) {
      await defaultEnterNativeFullscreen();
    } else {
      await defaultExitNativeFullscreen();
    }
    if (mounted) setState(() => _fullscreen = value);
  }

  Future<void> _back() async {
    if (_fullscreen) {
      await _setFullscreen(false);
      return;
    }
    if (mounted) Navigator.of(context).maybePop();
  }

  /// true = tecla tratada.
  bool _onKey(LogicalKeyboardKey key) {
    final action = actionForVod(key);
    if (action == null) {
      // Qualquer outra tecla (↑/↓, OK) só mostra os controles.
      _show();
      return false;
    }
    switch (action) {
      case PlayerAction.seekBack:
        _seekBy(-_seekStep);
      case PlayerAction.seekForward:
        _seekBy(_seekStep);
      case PlayerAction.togglePause:
        _player.playOrPause();
        _show();
      case PlayerAction.toggleFullscreen:
        _setFullscreen(!_fullscreen);
      case PlayerAction.back:
        _back();
      case PlayerAction.mute:
        setState(() => _muted = !_muted);
        _player.setVolume(_muted ? 0 : 100);
      default:
        break;
    }
    return true;
  }

  String _label(String? title, String? lang, int i, String kind) =>
      title ?? lang ?? '$kind ${i + 1}';

  List<TrackOption> get _audioOptions => [
    for (final (i, t)
        in _tracks.audio.where((t) => t.id != 'auto' && t.id != 'no').indexed)
      TrackOption(t.id, _label(t.title, t.language, i, 'Faixa')),
  ];

  List<TrackOption> get _subtitleOptions => [
    const TrackOption('no', 'Desligadas'),
    for (final (i, t)
        in _tracks.subtitle
            .where((t) => t.id != 'auto' && t.id != 'no')
            .indexed)
      TrackOption(t.id, _label(t.title, t.language, i, 'Legenda')),
  ];

  @override
  void dispose() {
    _hideTimer?.cancel();
    _openTimer?.cancel();
    _tracker.removeListener(_onTracker);
    _tracker.dispose();
    for (final s in _subs) {
      s.cancel();
    }
    if (_fullscreen) defaultExitNativeFullscreen();
    _player.dispose();
    _keys.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final status = _tracker.status;
    return PopScope(
      canPop: !_fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: PlayerKeyScope(
          focusNode: _keys,
          onKey: _onKey,
          child: MouseRegion(
            onHover: (_) => _show(),
            child: GestureDetector(
              onTap: () => _showControls
                  ? setState(() => _showControls = false)
                  : _show(),
              onDoubleTap: () => _setFullscreen(!_fullscreen),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Video(controller: _video, controls: NoVideoControls),
                  if (status == TuneStatus.opening)
                    const Center(child: CircularProgressIndicator()),
                  if (status == TuneStatus.failed)
                    const Center(
                      child: Text(
                        'Este título não abriu. Tente outra versão.',
                        style: TextStyle(fontSize: 20),
                      ),
                    ),
                  if (_showControls || status == TuneStatus.failed) ...[
                    Positioned(
                      top: 16,
                      left: 16,
                      right: 16,
                      child: Row(
                        children: [
                          ExcludeFocus(
                            child: IconButton(
                              tooltip: 'Voltar',
                              onPressed: _back,
                              icon: const Icon(Icons.arrow_back),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.item.title,
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (widget.item.subtitle != null)
                                  Text(
                                    widget.item.subtitle!,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            widget.item.source.label,
                            style: const TextStyle(color: Brand.accent),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 24,
                      right: 24,
                      bottom: 24,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ExcludeFocus(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  tooltip: 'Voltar 10 s',
                                  onPressed: () => _seekBy(-_seekStep),
                                  icon: const Icon(Icons.replay_10, size: 32),
                                ),
                                IconButton(
                                  tooltip: _playing ? 'Pausar' : 'Tocar',
                                  onPressed: () {
                                    _player.playOrPause();
                                    _show();
                                  },
                                  icon: Icon(
                                    _playing ? Icons.pause : Icons.play_arrow,
                                    size: 40,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Avançar 10 s',
                                  onPressed: () => _seekBy(_seekStep),
                                  icon: const Icon(Icons.forward_10, size: 32),
                                ),
                                IconButton(
                                  tooltip: 'Tela cheia',
                                  onPressed: () => _setFullscreen(!_fullscreen),
                                  icon: const Icon(Icons.fullscreen, size: 28),
                                ),
                              ],
                            ),
                          ),
                          VodControls(
                            position: _position,
                            duration: _duration,
                            onSeek: (d) {
                              _player.seek(d);
                              _show();
                            },
                            audioTracks: _audioOptions,
                            subtitleTracks: _subtitleOptions,
                            onAudio: (id) => _player.setAudioTrack(
                              _tracks.audio.firstWhere((t) => t.id == id),
                            ),
                            onSubtitle: (id) => _player.setSubtitleTrack(
                              id == 'no'
                                  ? SubtitleTrack.no()
                                  : _tracks.subtitle.firstWhere(
                                      (t) => t.id == id,
                                    ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            '← → 10 s · Espaço pausa · F tela cheia · Esc volta',
                            style: TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
