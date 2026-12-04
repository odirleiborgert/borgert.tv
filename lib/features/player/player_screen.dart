import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import '../../app/open_players.dart';

import 'package:media_kit_video/media_kit_video.dart';

import '../../app/fullscreen.dart';
import '../../app/playback_providers.dart';
import '../../core/playback_prefs.dart';
import '../../app/parental_providers.dart';
import '../../app/brand.dart';
import '../../app/providers.dart';
import '../../core/channel.dart';
import '../../core/storage.dart';
import '../../widgets/focusable_tile.dart';
import '../epg/now_next.dart';
import '../epg/schedule_panel.dart';
import '../../app/channel_providers.dart';
import '../../core/channel_prefs.dart';
import '../live/channel_logo.dart';
import '../live/channel_number_overlay.dart';
import 'player_controls.dart';
import 'live_stats_panel.dart';
import 'live_sync.dart';
import 'player_keys.dart';
import 'tune_tracker.dart';

const _openTimeout = Duration(seconds: 15);
const _bannerDuration = Duration(seconds: 3);

/// Abre o player de canais (substituível nos testes, onde o mpv não carrega).
final playChannelsProvider =
    Provider<Future<void> Function(BuildContext, List<Channel>, int)>(
      (ref) =>
          (context, channels, index) => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  PlayerScreen(channels: channels, initialIndex: index),
            ),
          ),
    );

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({
    super.key,
    required this.channels,
    required this.initialIndex,
  });
  final List<Channel> channels;
  final int initialIndex;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  // Trocados juntos quando o canal pede outro decodificador ([_useDecoder]).
  late Player _player;
  late VideoController _video;
  late LiveSync _sync;
  late VideoDecoder _decoder;
  final List<StreamSubscription<Object?>> _playerSubs = [];

  bool _showStats = false;
  final _keysFocus = FocusNode(debugLabel: 'player-keys');

  late int _index = widget.initialIndex;

  /// Lista em uso (muda para a completa se o número digitado estiver fora).
  late List<Channel> _channels = widget.channels;
  late final _number = NumberEntryController(onNumber: _tuneNumber)
    ..addListener(() {
      if (mounted) setState(() {});
    });
  bool _showList = false;
  bool _showBanner = true;
  bool _fullscreen = false;
  bool _muted = false;
  final _tracker = TuneTracker();
  late final Future<Storage> _storage;
  Future<void> _prefsReady = Future.value();
  PlaybackPrefs _prefs = PlaybackPrefs.defaults;
  Timer? _bannerTimer;
  Timer? _openTimer;

  bool get _opened => _tracker.status == TuneStatus.playing;
  String? get _error => tuneMessage(_tracker.status);

  Channel get _channel => _channels[_index];

  @override
  void initState() {
    super.initState();
    videoOnScreen(true);
    _tracker.addListener(_onTrackerChange);
    // Pega o Storage uma vez: usar ref depois de await pode cair num widget
    // já desmontado (Esc durante a abertura do canal).
    _storage = ref.read(storageProvider.future);
    _attach(
      ref.read(playbackPrefsProvider).value?.decoder ?? VideoDecoder.hardware,
    );
    // Ajustes de reprodução (latência, volume) antes do primeiro canal.
    _prefsReady = ref
        .read(playbackPrefsProvider.future)
        .then((p) async {
          if (mounted) setState(() => _prefs = p);
          await applyPlayback(_player, p, live: true);
        })
        .catchError((Object _) {});
    _tune(_index);
  }

  /// Cria o player com o decodificador [d] (o do Android não troca depois
  /// de criado: a saída de vídeo é fixa).
  void _attach(VideoDecoder d) {
    final player = _openPlayer();
    _decoder = d;
    _player = player;
    _video = VideoController(player, configuration: videoControllerConfig(d));
    _sync = LiveSync(player);
    _playerSubs.addAll([
      player.stream.width.listen((w) {
        if ((w ?? 0) > 0) _tracker.onVideoFrame();
      }),
      // Canais só de áudio (rádios) não têm largura: o tempo andando basta.
      player.stream.position.listen((p) {
        if (p > Duration.zero) _tracker.onAudioProgress();
      }),
      player.stream.error.listen((_) => _tracker.onError()),
    ]);
  }

  void _detach() {
    for (final s in _playerSubs) {
      s.cancel();
    }
    _playerSubs.clear();
    _sync.dispose();
    OpenPlayers.instance.release(_player);
  }

  /// Troca o player quando o canal pede outro decodificador.
  Future<void> _useDecoder(VideoDecoder d) async {
    if (d == _decoder) return;
    _detach();
    setState(() => _attach(d));
    await applyPlayback(_player, _prefs, live: true);
  }

  /// Decodificador para o canal: o dos Ajustes, ou software se o canal já
  /// falhou no hardware nesta sessão.
  VideoDecoder _decoderFor(Channel c) =>
      _softwareOnly.contains(c.url) ? VideoDecoder.software : _prefs.decoder;

  void _onTrackerChange() {
    if (_tracker.status != TuneStatus.opening) _openTimer?.cancel();
    // Não abriu no hardware: tenta de novo no software (alguns canais o chip
    // da TV Box não aceita) e lembra para as próximas vezes.
    if (_tracker.status == TuneStatus.failed &&
        _decoder == VideoDecoder.hardware &&
        Platform.isAndroid &&
        _softwareOnly.add(_channel.url)) {
      _tune(_index);
      return;
    }
    if (mounted) setState(() {});
  }

  Future<void> _tune(int index) async {
    setState(() {
      _index = index;
      _showBanner = true;
    });
    final gen = _tracker.start();
    _bannerTimer?.cancel();
    _bannerTimer = Timer(_bannerDuration, () {
      if (mounted) setState(() => _showBanner = false);
    });
    _openTimer?.cancel();
    _openTimer = Timer(_openTimeout, () => _tracker.onTimeout(gen));

    _sync.stop();
    final c = _channel;
    final headers = <String, String>{
      if (c.userAgent != null) 'User-Agent': c.userAgent!,
      if (c.referrer != null) 'Referer': c.referrer!,
    };
    _storage.then((s) => s.saveLastChannelUrl(c.url)).catchError((Object _) {});
    ref
        .read(recentChannelsProvider.notifier)
        .touch(c)
        .catchError((Object _) {});
    await _prefsReady;
    if (!mounted || _channel != c) return;
    await _useDecoder(_decoderFor(c));
    if (!mounted || _channel != c) return;
    // Vídeo protegido (DRM) derruba o mpv: nem tenta abrir.
    final unsupported = await ref.read(streamCheckProvider).isUnsupported(c);
    if (!mounted || _channel != c) return;
    if (unsupported) {
      _tracker.onUnsupported();
      await _player.stop().catchError((Object _) {});
      return;
    }
    try {
      await _player.open(
        Media(c.url, httpHeaders: headers.isEmpty ? null : headers),
      );
      if (mounted && _channel == c) {
        _sync.start(c.name, liveTargetSecs(_prefs));
      }
    } catch (_) {
      _tracker.onError();
    }
  }

  Future<void> _setFullscreen(bool value) async {
    await WindowFullscreen.player(value);
    if (mounted) setState(() => _fullscreen = value);
  }

  /// Esc: fecha a lista → sai da tela cheia → volta ao Ao vivo.
  Future<void> _back() async {
    if (_showList) {
      setState(() => _showList = false);
      _keysFocus.requestFocus();
      return;
    }
    if (_fullscreen) {
      await _setFullscreen(false);
      return;
    }
    if (mounted) Navigator.of(context).maybePop();
  }

  void _toggleList() {
    setState(() => _showList = !_showList);
    if (!_showList) _keysFocus.requestFocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final digit = _showList ? null : digitOf(event.logicalKey);
    if (digit != null) {
      _number.add(digit);
      return KeyEventResult.handled;
    }
    // OK do controle com a lista fechada: abre a lista de canais.
    if (!_showList && isOkKey(event.logicalKey)) {
      _toggleList();
      return KeyEventResult.handled;
    }
    final action = actionFor(event.logicalKey);
    if (action == null) return KeyEventResult.ignored;
    // Com a lista aberta, as setas e o Enter navegam na lista.
    if (_showList &&
        action != PlayerAction.toggleList &&
        action != PlayerAction.back) {
      return KeyEventResult.ignored;
    }
    switch (action) {
      case PlayerAction.next:
        _tune(wrapIndex(_index + 1, _channels.length));
      case PlayerAction.previous:
        _tune(wrapIndex(_index - 1, _channels.length));
      case PlayerAction.toggleList:
        _toggleList();
      case PlayerAction.toggleFullscreen:
        _setFullscreen(!_fullscreen);
      case PlayerAction.back:
        _back();
      case PlayerAction.togglePause:
        _player.playOrPause();
      case PlayerAction.play:
        _player.play();
      case PlayerAction.pause:
        _player.pause();
      case PlayerAction.guide:
        showSchedule(context, _channel).then((_) {
          if (mounted) _keysFocus.requestFocus();
        });
      case PlayerAction.seekBack ||
          PlayerAction.seekForward ||
          PlayerAction.nextEpisode ||
          PlayerAction.showControls:
        break; // só no modo filme
      case PlayerAction.stats:
        setState(() => _showStats = !_showStats);
      case PlayerAction.favorite:
        _toggleFavorite();
      case PlayerAction.mute:
        setState(() => _muted = !_muted);
        _player.setVolume(_muted ? 0 : 100);
    }
    return KeyEventResult.handled;
  }

  Future<void> _toggleFavorite() async {
    final c = _channel;
    final key = channelKey(c);
    await ref.read(channelFavoritesProvider.notifier).toggle(c);
    if (!mounted) return;
    final on = ref.read(channelFavoritesProvider).value?.contains(key) ?? false;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            on
                ? '★ ${c.name} adicionado aos favoritos'
                : '${c.name} removido dos favoritos',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  /// Número digitado: sintoniza na lista atual ou, se não estiver nela,
  /// passa para a lista completa.
  void _tuneNumber(int n) {
    final here = _channels.indexWhere((c) => c.number == n);
    if (here >= 0) {
      _tune(here);
      return;
    }
    final all = ref.read(channelsProvider).value ?? const <Channel>[];
    final c = channelByNumber(all, n);
    if (c == null) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text('Canal $n não existe')));
      return;
    }
    setState(() => _channels = all);
    _tune(all.indexOf(c));
  }

  @override
  void dispose() {
    _number.dispose();
    _bannerTimer?.cancel();
    _openTimer?.cancel();
    _tracker.removeListener(_onTrackerChange);
    _tracker.dispose();
    _detach();
    if (_fullscreen) WindowFullscreen.player(false);
    videoOnScreen(false);
    _keysFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_showList && !_fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: _keysFocus,
          autofocus: true,
          onKeyEvent: _onKey,
          child: GestureDetector(
            onDoubleTap: () => _setFullscreen(!_fullscreen),
            onTap: () => setState(() => _showBanner = !_showBanner),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Video(
                  key: ObjectKey(_video),
                  controller: _video,
                  controls: NoVideoControls,
                  fit: videoFit(_prefs),
                  subtitleViewConfiguration: SubtitleViewConfiguration(
                    style: subtitleStyle(_prefs),
                  ),
                ),
                if (!_opened && _error == null)
                  const Center(child: CircularProgressIndicator()),
                if (_error != null)
                  _ErrorBox(
                    message: _error!,
                    detail: _tracker.status == TuneStatus.unsupported
                        ? 'O vídeo deste canal é protegido (DRM) e o player não consegue abrir'
                        : null,
                  ),
                if (_number.active)
                  Positioned(
                    top: 24,
                    left: 24,
                    child: ChannelNumberOverlay(digits: _number.digits),
                  ),
                if (_showBanner || _error != null)
                  Positioned(
                    left: 24,
                    right: 24,
                    bottom: 24,
                    child: _Banner(channel: _channel, muted: _muted),
                  ),
                if (_showBanner && !_showList)
                  Positioned(
                    top: 16,
                    right: 16,
                    child: PlayerControls(
                      onBack: _back,
                      onPrevious: () =>
                          _tune(wrapIndex(_index - 1, _channels.length)),
                      onNext: () =>
                          _tune(wrapIndex(_index + 1, _channels.length)),
                      onList: _toggleList,
                      onFullscreen: () => _setFullscreen(!_fullscreen),
                    ),
                  ),
                if (_showStats && !_showList)
                  Positioned(
                    top: 16,
                    left: 16,
                    child: ListenableBuilder(
                      listenable: _sync,
                      builder: (_, _) => LiveStatsPanel(stats: _sync.stats),
                    ),
                  ),
                if (_showList)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: 0,
                    width: 360,
                    child: _ChannelList(
                      channels: _channels,
                      current: _index,
                      onSelect: (i) {
                        setState(() => _showList = false);
                        _keysFocus.requestFocus();
                        _tune(i);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.channel, required this.muted});
  final Channel channel;
  final bool muted;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Brand.background.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        Text(
          '${channel.number}',
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            color: Brand.accent,
          ),
        ),
        const SizedBox(width: 16),
        ChannelLogo(channel: channel, size: 48),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                channel.name,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                channel.group,
                style: const TextStyle(color: Brand.textSecondary),
              ),
              const SizedBox(height: 6),
              NowNext(channel: channel),
            ],
          ),
        ),
        if (muted) const Icon(Icons.volume_off),
        const SizedBox(width: 12),
        const Flexible(
          child: Text(
            '↑↓ canais · G guia · L lista · I info · Esc volta',
            style: TextStyle(color: Brand.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, this.detail});
  final String message;
  final String? detail;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.signal_wifi_bad, size: 48, color: Brand.textSecondary),
        const SizedBox(height: 12),
        Text(message, style: const TextStyle(fontSize: 20)),
        if (detail != null) ...[
          const SizedBox(height: 4),
          Text(detail!, style: const TextStyle(color: Brand.textSecondary)),
        ],
        const SizedBox(height: 4),
        const Text(
          'Use ↑ ↓ para trocar de canal',
          style: TextStyle(color: Brand.textSecondary),
        ),
      ],
    ),
  );
}

class _ChannelList extends StatefulWidget {
  const _ChannelList({
    required this.channels,
    required this.current,
    required this.onSelect,
  });
  final List<Channel> channels;
  final int current;
  final ValueChanged<int> onSelect;

  @override
  State<_ChannelList> createState() => _ChannelListState();
}

class _ChannelListState extends State<_ChannelList> {
  late final _scroll = ScrollController(
    initialScrollOffset: ((widget.current - 3).clamp(0, 1 << 30)) * 60.0,
  );
  final _currentNode = FocusNode(debugLabel: 'canal-atual');

  @override
  void initState() {
    super.initState();
    // autofocus não age quando o player já tem o foco: pede explicitamente.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _currentNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _currentNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    color: Brand.background.withValues(alpha: 0.92),
    child: FocusTraversalGroup(
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.all(12),
        itemExtent: 60,
        itemCount: widget.channels.length,
        itemBuilder: (_, i) {
          final c = widget.channels[i];
          return FocusableTile(
            focusNode: i == widget.current ? _currentNode : null,
            selected: i == widget.current,
            onSelect: () => widget.onSelect(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${c.number}',
                      style: const TextStyle(color: Brand.textSecondary),
                    ),
                  ),
                  ChannelLogo(channel: c, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}

/// Canais que não abriram no decodificador de hardware (nesta sessão):
/// abrem direto no software.
final _softwareOnly = <String>{};

/// Player novo, registrado para ser liberado antes de o app fechar.
Player _openPlayer() {
  final p = Player();
  OpenPlayers.instance.add(p, p.dispose);
  return p;
}
