import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import '../../app/open_players.dart';

import 'package:media_kit_video/media_kit_video.dart';

import '../../app/fullscreen.dart';
import '../../app/playback_providers.dart';
import '../../core/playback_prefs.dart';
import '../../app/media_extras.dart';
import '../../app/watch_providers.dart';
import '../../app/vod_providers.dart';
import '../../core/vod/online_subtitles.dart';
import '../../core/vod/skip_segments.dart';
import '../../core/vod/vod_catalog.dart';
import 'next_episode_overlay.dart';
import 'vod_session.dart';
import 'tune_tracker.dart';
import 'vod_controls.dart';
import 'vod_overlay.dart';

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
    this.media,
    this.alternatives = const [],
  });
  final String title;

  /// Qual título é (pular abertura, legendas online); null = não busca.
  final VodMedia? media;

  /// Outras versões do mesmo vídeo, na ordem em que vale tentar.
  final List<VodSource> alternatives;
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

const _openTimeout = Duration(seconds: 20);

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
  late final VideoController _video = VideoController(
    _player,
    configuration: videoControllerConfig(
      ref.read(playbackPrefsProvider).value?.decoder ?? VideoDecoder.hardware,
    ),
  );
  final _tracker = TuneTracker();
  final List<StreamSubscription<Object?>> _subs = [];

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Tracks _tracks = const Tracks();
  bool _playing = false;
  late bool _fullscreen = widget.startFullscreen;
  bool _muted = false;
  PlaybackPrefs _prefs = PlaybackPrefs.defaults;

  /// Velocidade deste vídeo (o próximo episódio volta a 1×).
  double _speed = 1;

  /// Versão tocando agora e as que já falharam ao abrir.
  late VodSource _source = widget.item.source;
  late final List<VodSource> _versions = [
    widget.item.source,
    ...widget.item.alternatives,
  ];
  final Set<String> _failedUrls = {};

  /// Já mostrou imagem/som nesta versão (falha depois disso não troca).
  bool _everPlayed = false;

  /// Abertura, resumo e créditos (TheIntroDB) e legendas da internet.
  List<SkipSegment> _skips = const [];
  List<OnlineSubtitle> _online = const [];
  final Set<SkipSegment> _autoSkipped = {};

  /// O aviso do próximo episódio veio dos créditos (Cancelar continua).
  bool _nextFromCredits = false;
  bool _creditsDismissed = false;

  /// Legenda escolhida ('no', id da faixa ou 'ext:N') e atraso.
  String? _subtitleId;
  double _subDelay = 0;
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
          if (!mounted) return;
          setState(() => _position = p);
          _checkSegment();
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
          if (!p) _saveProgress();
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

    // Ajustes de reprodução antes de abrir (volume equilibrado).
    _tracker.start();
    ref
        .read(playbackPrefsProvider.future)
        .then((p) async {
          if (mounted) setState(() => _prefs = p);
          await applyPlayback(_player, p, live: false);
        })
        .catchError((Object _) {})
        .then((_) {
          if (mounted) _openSource(_source, widget.item.startAt);
        });
    final media = widget.item.media;
    if (media != null) {
      ref.listenManual(skipSegmentsProvider(media), (_, next) {
        if (next.value case final v? when mounted) setState(() => _skips = v);
      }, fireImmediately: true);
      ref.listenManual(onlineSubtitlesProvider(media), (_, next) {
        if (next.value case final v? when mounted) setState(() => _online = v);
      }, fireImmediately: true);
    }
    _saveTimer = Timer.periodic(_saveEvery, (_) {
      if (_playing) _saveProgress();
    });
  }

  void _saveProgress() => _session.save(_position, _duration);

  /// Abre uma versão a partir de [at] (vale também para trocar de versão).
  Future<void> _openSource(VodSource src, Duration at) async {
    final gen = _tracker.start();
    _openTimer?.cancel();
    _openTimer = Timer(_openTimeout, () => _tracker.onTimeout(gen));
    final headers = <String, String>{
      if (src.userAgent != null) 'User-Agent': src.userAgent!,
      if (src.referrer != null) 'Referer': src.referrer!,
    };
    try {
      await _player.open(
        Media(
          src.url,
          httpHeaders: headers.isEmpty ? null : headers,
          start: at > Duration.zero ? at : null,
        ),
      );
    } catch (_) {
      if (mounted && _source == src) _tracker.onError();
    }
  }

  /// A versão não abriu: tenta a próxima que ainda não falhou.
  void _tryNextVersion() {
    _failedUrls.add(_source.url);
    final next = _versions.where((v) => !_failedUrls.contains(v.url));
    if (next.isEmpty) return; // fica a mensagem de falha
    final failed = _source;
    _useVersion(
      next.first,
      _position > Duration.zero ? _position : widget.item.startAt,
    );
    _toast('${failed.label} não abriu — tentando ${_source.label}');
  }

  /// Troca de versão (sozinho ou pelo botão), no mesmo ponto do vídeo.
  void _useVersion(VodSource v, Duration at) {
    setState(() {
      _source = v;
      _everPlayed = false;
      _subtitleId = null;
    });
    _session.url = v.url;
    _openSource(v, at);
  }

  /// Versão que funcionou vira a preferida do título.
  void _rememberVersion() {
    final key = widget.item.seriesKey ?? widget.item.media?.titleKey;
    if (key == null) return;
    ref
        .read(preferredVersionProvider.notifier)
        .choose(key, _source.label)
        .catchError((Object _) {});
  }

  void _toast(String text) => ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
    );

  /// Trecho (abertura, resumo, créditos) em que o vídeo está.
  SkipSegment? get _segment => _prefs.skip == SkipMode.off
      ? null
      : segmentAt(_skips, _position, _duration);

  /// Botão "Pular…" na tela (créditos de série viram o aviso do próximo).
  SkipSegment? get _skipButton {
    final seg = _segment;
    if (seg == null || _showNext) return null;
    if (seg.kind == SkipKind.credits && widget.item.next != null) return null;
    return seg;
  }

  void _checkSegment() {
    final seg = _segment;
    if (seg == null || _showNext) return;
    if (seg.kind == SkipKind.credits) {
      if (widget.item.next != null && !_creditsDismissed) {
        setState(() {
          _showNext = true;
          _nextFromCredits = true;
        });
      }
      return;
    }
    if (_prefs.skip == SkipMode.auto && _autoSkipped.add(seg)) _skip(seg);
  }

  void _skip(SkipSegment seg) {
    if (seg.kind == SkipKind.credits) {
      // Filme: pular os créditos encerra (conta como visto).
      _session.completed(_duration, _duration);
      _back(force: true);
      return;
    }
    _player.seek(seg.endIn(_duration));
  }

  void _onEnded() {
    if (!mounted || _showNext) return;
    switch (_session.completed(_position, _duration)) {
      case EndAction.showNext:
        setState(() => _showNext = true);
      case EndAction.back:
        _back(force: true);
      case EndAction.none:
        break; // acabou antes da hora: parado, a barra fica na tela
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
    // Do meio dos créditos: o episódio conta como visto.
    if (_nextFromCredits) _session.completed(_duration, _duration);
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
    final status = _tracker.status;
    if (status != TuneStatus.opening) _openTimer?.cancel();
    if (!mounted) return;
    if (status == TuneStatus.playing && !_everPlayed) {
      _everPlayed = true;
      if (_source != widget.item.source) _rememberVersion();
    }
    setState(() {});
    if (status == TuneStatus.failed && !_everPlayed) _tryNextVersion();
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
    // pop (não maybePop): os controles seguram o "voltar" para decidir.
    if (mounted) Navigator.of(context).pop();
  }

  void _onSubtitle(String id) {
    setState(() => _subtitleId = id);
    if (id.startsWith('ext:')) {
      final sub = _online[int.parse(id.substring(4))];
      _player.setSubtitleTrack(
        SubtitleTrack.uri(sub.url, title: sub.label, language: sub.language),
      );
      return;
    }
    _player.setSubtitleTrack(
      id == 'no'
          ? SubtitleTrack.no()
          : _tracks.subtitle.firstWhere((t) => t.id == id),
    );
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
    for (final (i, sub) in _online.indexed) TrackOption('ext:$i', sub.label),
  ];

  /// Cancelar no aviso: nos créditos continua assistindo; no fim, sai.
  void _cancelNext() {
    if (_nextFromCredits) {
      setState(() {
        _showNext = false;
        _nextFromCredits = false;
        _creditsDismissed = true;
      });
      return;
    }
    _back(force: true);
  }

  @override
  void dispose() {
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
    // Gravar mexe no estado do app: fora do desmontar da tela.
    final session = _session, history = _history;
    final pos = _position, dur = _duration;
    Future(() {
      session.finish(pos, dur);
      return history.flush();
    });
    super.dispose();
  }

  /// Fileira de botões (só os que fazem sentido neste vídeo).
  List<VodMenuButton> get _menus {
    final audio = _audioOptions;
    final subs = _subtitleOptions;
    final versions = [for (final v in _versions) TrackOption(v.url, v.label)];
    final hasSub = _subtitleId != null && _subtitleId != 'no';
    return [
      if (audio.length > 1)
        VodMenuButton(
          icon: Icons.audiotrack,
          label: 'Áudio',
          onPressed: (ctx) async {
            final id = await pickOption(ctx, 'Áudio', audio);
            if (id == null || !mounted) return;
            _player.setAudioTrack(_tracks.audio.firstWhere((t) => t.id == id));
          },
        ),
      if (subs.length > 1)
        VodMenuButton(
          icon: Icons.subtitles,
          label: 'Legendas',
          onPressed: (ctx) async {
            final id = await pickOption(
              ctx,
              'Legendas',
              subs,
              current: _subtitleId,
            );
            if (id != null && mounted) _onSubtitle(id);
          },
        ),
      if (hasSub)
        VodMenuButton(
          icon: Icons.av_timer,
          label: _subDelay == 0
              ? 'Sincronia'
              : 'Sincronia ${delayLabel(_subDelay)}',
          onPressed: (ctx) async {
            final id = await pickOption(ctx, 'Sincronia da legenda', [
              for (final v in kSubDelays) TrackOption('$v', delayLabel(v)),
            ], current: '$_subDelay');
            if (id == null || !mounted) return;
            final v = double.parse(id);
            setState(() => _subDelay = v);
            setSubtitleDelay(_player, v);
          },
        ),
      if (versions.length > 1)
        VodMenuButton(
          icon: Icons.swap_horiz,
          label: 'Versão',
          onPressed: (ctx) async {
            final url = await pickOption(
              ctx,
              'Versão',
              versions,
              current: _source.url,
            );
            if (url == null || !mounted) return;
            final v = _versions.firstWhere((v) => v.url == url);
            if (v == _source) return;
            _failedUrls.remove(url);
            _useVersion(v, _position);
            _rememberVersion();
          },
        ),
      VodMenuButton(
        icon: Icons.speed,
        label: 'Velocidade ${speedLabel(_speed)}',
        onPressed: (ctx) async {
          final id = await pickOption(ctx, 'Velocidade', [
            for (final v in kSpeeds) TrackOption('$v', speedLabel(v)),
          ], current: '$_speed');
          if (id == null || !mounted) return;
          final v = double.parse(id);
          setState(() => _speed = v);
          _player.setRate(v);
        },
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final status = _tracker.status;
    final skip = _skipButton;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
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
          if (status == TuneStatus.failed)
            const Center(
              child: Text(
                'Este título não abriu. Tente outra versão.',
                style: TextStyle(fontSize: 20),
              ),
            ),
          VodOverlay(
            title: widget.item.title,
            subtitle: widget.item.subtitle,
            badge: _source.label,
            position: _position,
            duration: _duration,
            playing: _playing,
            onPlay: _player.play,
            onPause: _player.pause,
            onSeek: _player.seek,
            onExit: _back,
            onFullscreen: () => _setFullscreen(!_fullscreen),
            onNextEpisode: widget.item.next == null ? null : _playNext,
            onMute: () {
              setState(() => _muted = !_muted);
              _player.setVolume(_muted ? 0 : 100);
            },
            menus: _menus,
            skipLabel: skip == null ? null : skipLabel(skip.kind),
            onSkip: skip == null ? null : () => _skip(skip),
            blocked: _showNext,
            keepVisible: status == TuneStatus.failed,
          ),
          if (_showNext)
            Positioned(
              right: 32,
              bottom: 32,
              child: NextEpisodeOverlay(
                title: widget.item.nextLabel ?? widget.item.title,
                onPlay: _playNext,
                onCancel: _cancelNext,
              ),
            ),
        ],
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
