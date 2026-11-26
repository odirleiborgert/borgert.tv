import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../app/brand.dart';
import '../../app/providers.dart';
import '../../core/channel.dart';
import '../../widgets/focusable_tile.dart';
import '../live/channel_logo.dart';
import 'player_keys.dart';

const _openTimeout = Duration(seconds: 15);
const _bannerDuration = Duration(seconds: 3);

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key, required this.channels, required this.initialIndex});
  final List<Channel> channels;
  final int initialIndex;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  late final Player _player = Player();
  late final VideoController _video = VideoController(_player);
  final _keysFocus = FocusNode(debugLabel: 'player-keys');
  final List<StreamSubscription<Object?>> _subs = [];

  late int _index = widget.initialIndex;
  bool _showList = false;
  bool _showBanner = true;
  bool _fullscreen = false;
  bool _muted = false;
  bool _opened = false;
  String? _error;
  Timer? _bannerTimer;
  Timer? _openTimer;

  Channel get _channel => widget.channels[_index];

  @override
  void initState() {
    super.initState();
    _subs.add(_player.stream.width.listen((w) {
      if ((w ?? 0) > 0 && !_opened && mounted) {
        _openTimer?.cancel();
        setState(() => _opened = true);
      }
    }));
    _subs.add(_player.stream.error.listen((_) {
      if (!_opened) _fail();
    }));
    _tune(_index);
  }

  void _fail() {
    _openTimer?.cancel();
    if (mounted) setState(() => _error = 'Este canal não abriu');
  }

  Future<void> _tune(int index) async {
    setState(() {
      _index = index;
      _opened = false;
      _error = null;
      _showBanner = true;
    });
    _bannerTimer?.cancel();
    _bannerTimer = Timer(_bannerDuration, () {
      if (mounted) setState(() => _showBanner = false);
    });
    _openTimer?.cancel();
    _openTimer = Timer(_openTimeout, () {
      if (!_opened) _fail();
    });

    final c = _channel;
    final headers = <String, String>{
      if (c.userAgent != null) 'User-Agent': c.userAgent!,
      if (c.referrer != null) 'Referer': c.referrer!,
    };
    try {
      await _player.open(Media(c.url, httpHeaders: headers.isEmpty ? null : headers));
    } catch (_) {
      _fail();
    }
    final storage = await ref.read(storageProvider.future);
    await storage.saveLastChannelUrl(c.url);
  }

  Future<void> _setFullscreen(bool value) async {
    if (value) {
      await defaultEnterNativeFullscreen();
    } else {
      await defaultExitNativeFullscreen();
    }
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
    final action = actionFor(event.logicalKey);
    if (action == null) return KeyEventResult.ignored;
    // Com a lista aberta, as setas e o Enter navegam na lista.
    if (_showList && action != PlayerAction.toggleList && action != PlayerAction.back) {
      return KeyEventResult.ignored;
    }
    switch (action) {
      case PlayerAction.next:
        _tune(wrapIndex(_index + 1, widget.channels.length));
      case PlayerAction.previous:
        _tune(wrapIndex(_index - 1, widget.channels.length));
      case PlayerAction.toggleList:
        _toggleList();
      case PlayerAction.toggleFullscreen:
        _setFullscreen(!_fullscreen);
      case PlayerAction.back:
        _back();
      case PlayerAction.togglePause:
        _player.playOrPause();
      case PlayerAction.mute:
        setState(() => _muted = !_muted);
        _player.setVolume(_muted ? 0 : 100);
    }
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _openTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    if (_fullscreen) defaultExitNativeFullscreen();
    _player.dispose();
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
                Video(controller: _video, controls: NoVideoControls),
                if (!_opened && _error == null)
                  const Center(child: CircularProgressIndicator()),
                if (_error != null) _ErrorBox(message: _error!),
                if (_showBanner || _error != null)
                  Positioned(
                    left: 24,
                    right: 24,
                    bottom: 24,
                    child: _Banner(channel: _channel, muted: _muted),
                  ),
                if (_showList)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: 0,
                    width: 360,
                    child: _ChannelList(
                      channels: widget.channels,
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
        child: Row(children: [
          Text('${channel.number}',
              style: const TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w700, color: Brand.accent)),
          const SizedBox(width: 16),
          ChannelLogo(channel: channel, size: 48),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(channel.name,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                Text(channel.group, style: const TextStyle(color: Colors.white60)),
              ],
            ),
          ),
          if (muted) const Icon(Icons.volume_off),
          const SizedBox(width: 12),
          const Flexible(
            child: Text('↑↓ canais · L lista · F tela cheia · Esc volta',
                style: TextStyle(color: Colors.white54),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
        ]),
      );
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.signal_wifi_bad, size: 48, color: Colors.white54),
          const SizedBox(height: 12),
          Text(message, style: const TextStyle(fontSize: 20)),
          const SizedBox(height: 4),
          const Text('Use ↑ ↓ para trocar de canal',
              style: TextStyle(color: Colors.white54)),
        ]),
      );
}

class _ChannelList extends StatefulWidget {
  const _ChannelList({required this.channels, required this.current, required this.onSelect});
  final List<Channel> channels;
  final int current;
  final ValueChanged<int> onSelect;

  @override
  State<_ChannelList> createState() => _ChannelListState();
}

class _ChannelListState extends State<_ChannelList> {
  late final _scroll = ScrollController(
      initialScrollOffset: ((widget.current - 3).clamp(0, 1 << 30)) * 60.0);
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
                  child: Row(children: [
                    SizedBox(
                        width: 40,
                        child: Text('${c.number}',
                            style: const TextStyle(color: Colors.white54))),
                    ChannelLogo(channel: c, size: 36),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Text(c.name,
                            maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ]),
                ),
              );
            },
          ),
        ),
      );
}
