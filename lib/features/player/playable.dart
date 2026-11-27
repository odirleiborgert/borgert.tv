import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import '../../app/open_players.dart';

import 'package:media_kit_video/media_kit_video.dart';

import '../../app/fullscreen.dart';
import '../../app/playback_providers.dart';
import '../../core/playback_prefs.dart';
import '../../app/brand.dart';
import '../../app/watch_providers.dart';
import '../../core/vod/vod_catalog.dart';
import 'next_episode_overlay.dart';
import 'player_key_scope.dart';
import 'vod_session.dart';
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
    this.nextLabel,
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

  /// "T1 · E03" do próximo, para o aviso.
  final String? nextLabel;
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
class VodPlayerScreen extends ConsumerStatefulWidget {
  const VodPlayerScreen({
    super.key,
    required this.item,
    this.startFullscreen = false,
  });
  final Playable item;

  /// Ao passar para o próximo episódio já em tela cheia.
  final bool startFullscreen;

  @override
  ConsumerState<VodPlayerScreen> createState() => _VodPlayerScreenState();
}

const _saveEvery = Duration(seconds: 10);

class _VodPlayerScreenState extends ConsumerState<VodPlayerScreen> {
  late final WatchHistoryNotifier _history;
  late final VodSession _session;
  Timer? _saveTimer;
  bool _showNext = false;
  bool _handingOver = false;
  late final Player _player = _openPlayer();
  late final VideoController _video = VideoController(_player);
  final _keys = FocusNode(debugLabel: 'vod-keys');
  final _tracker = TuneTracker();
  final List<StreamSubscription<Object?>> _subs = [];

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Tracks _tracks = const Tracks();
  bool _playing = false;
  bool _showControls = true;
  late bool _fullscreen = widget.startFullscreen;
  bool _muted = false;
  PlaybackPrefs _prefs = PlaybackPrefs.defaults;

  /// Velocidade deste vídeo (o próximo episódio volta a 1×).
  double _speed = 1;
  Timer? _hideTimer;
  Timer? _openTimer;

  @override
  void initState() {
    super.initState();
    // Lido já aqui: no dispose o ref não pode mais ser usado.
    _history = ref.read(watchHistoryProvider.notifier);
    _session = VodSession(item: widget.item, record: _history.record);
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
          if (!p) {
            _show(stay: true);
            _saveProgress();
          }
        }),
      )
      ..add(
        s.completed.listen((done) {
          if (done) {
            _onEnded();
          } else {
            _session.resumed();
          }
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
    // Ajustes de reprodução antes de abrir (volume equilibrado).
    ref
        .read(playbackPrefsProvider.future)
        .then((p) async {
          if (mounted) setState(() => _prefs = p);
          await applyPlayback(_player, p, live: false);
        })
        .catchError((Object _) {})
        .then(
          (_) => _player.open(
            Media(
              src.url,
              httpHeaders: headers.isEmpty ? null : headers,
              start: widget.item.startAt > Duration.zero
                  ? widget.item.startAt
                  : null,
            ),
          ),
        )
        .catchError((Object _) => _tracker.onError());
    _show();
    _saveTimer = Timer.periodic(_saveEvery, (_) {
      if (_playing) _saveProgress();
    });
  }

  void _saveProgress() => _session.save(_position, _duration);

  void _onEnded() {
    if (!mounted || _showNext) return;
    switch (_session.completed(_position, _duration)) {
      case EndAction.showNext:
        setState(() => _showNext = true);
      case EndAction.back:
        _back(force: true);
      case EndAction.none:
        _show(stay: true); // acabou antes da hora: fica com os controles
    }
  }

  /// Troca este player pelo do próximo episódio (uma vez só).
  Future<void> _playNext() async {
    final next = await _session.takeNext();
    if (!mounted) return;
    if (next == null) {
      if (_showNext) _back(force: true);
      return;
    }
    _session.finish(_position, _duration);
    _handingOver = true;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) =>
            VodPlayerScreen(item: next, startFullscreen: _fullscreen),
      ),
    );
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
    await WindowFullscreen.player(value);
    if (mounted) setState(() => _fullscreen = value);
  }

  Future<void> _back({bool force = false}) async {
    if (_fullscreen) {
      await _setFullscreen(false);
      if (!force) return;
      // Espera o quadro em que a tela deixa de bloquear o "voltar".
      await WidgetsBinding.instance.endOfFrame;
    }
    if (mounted) Navigator.of(context).maybePop();
  }

  /// true = tecla tratada.
  bool _onKey(LogicalKeyboardKey key) {
    // Com o aviso do próximo episódio na tela, as teclas são dele.
    if (_showNext) return false;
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
      case PlayerAction.nextEpisode:
        if (widget.item.next != null) _playNext();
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
    _saveTimer?.cancel();
    // Primeiro solta o vídeo (nada pode impedir isso).
    if (_fullscreen && !_handingOver) WindowFullscreen.player(false);
    OpenPlayers.instance.release(_player);
    _keys.dispose();
    // Gravar mexe no estado do app: fora do desmontar da tela.
    final session = _session, history = _history;
    final pos = _position, dur = _duration;
    Future(() {
      session.finish(pos, dur);
      return history.flush();
    });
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
                  Video(
                    controller: _video,
                    controls: NoVideoControls,
                    fit: videoFit(_prefs),
                    subtitleViewConfiguration: SubtitleViewConfiguration(
                      style: subtitleStyle(_prefs),
                    ),
                  ),
                  if (status == TuneStatus.opening)
                    const Center(child: CircularProgressIndicator()),
                  if (_showNext)
                    Positioned(
                      right: 32,
                      bottom: 32,
                      child: NextEpisodeOverlay(
                        title: widget.item.nextLabel ?? widget.item.title,
                        onPlay: _playNext,
                        onCancel: () => _back(force: true),
                      ),
                    ),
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
                                      color: Brand.textSecondary,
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
                            speed: _speed,
                            onSpeed: (v) {
                              setState(() => _speed = v);
                              _player.setRate(v);
                            },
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
                              color: Brand.textSecondary,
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

/// Player novo, registrado para ser liberado antes de o app fechar.
Player _openPlayer() {
  final p = Player();
  OpenPlayers.instance.add(p, p.dispose);
  return p;
}
