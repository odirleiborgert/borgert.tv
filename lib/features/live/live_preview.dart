import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import '../../app/open_players.dart';

import 'package:media_kit_video/media_kit_video.dart';

import '../../app/playback_providers.dart';
import '../../app/providers.dart';
import '../../core/playback_prefs.dart';
import '../../app/brand.dart';
import '../../app/epg_provider.dart';
import '../../core/channel.dart';
import '../../core/epg/epg_guide.dart';
import '../../core/epg/programme.dart';
import '../epg/epg_format.dart';
import 'channel_logo.dart';

/// Espera o foco parar antes de abrir o vídeo (rolar a lista não abre streams).
const kPreviewDelay = Duration(seconds: 1);
const _previewTimeout = Duration(seconds: 15);

/// Vídeo da prévia (substituível nos testes, onde o mpv não carrega).
/// Chama `onError` se o canal não abrir.
final livePreviewVideoProvider =
    Provider<Widget Function(Channel channel, VoidCallback onError)>(
      (ref) =>
          (channel, onError) => _MpvPreview(
            key: ValueKey(channel.url),
            channel: channel,
            onError: onError,
          ),
    );

/// Prévia que está tocando agora: quem abre o player espera ela parar
/// (contas de IPTV costumam aceitar uma conexão só).
class ActivePreview {
  Future<void> Function()? _stop;

  void register(Future<void> Function() stop) => _stop = stop;

  void unregister(Future<void> Function() stop) {
    if (identical(_stop, stop)) _stop = null;
  }

  /// Para e libera o vídeo da prévia (se houver) e espera terminar.
  Future<void> stop() async {
    final s = _stop;
    _stop = null;
    if (s != null) await s();
  }
}

final activePreviewProvider = Provider<ActivePreview>((ref) => ActivePreview());

/// "faltam 1h45" / "faltam 25 min".
String remainingLabel(Duration d) {
  final min = (d.inSeconds / 60).ceil().clamp(1, 1 << 30);
  if (min < 60) return 'faltam $min min';
  return 'faltam ${min ~/ 60}h${(min % 60).toString().padLeft(2, '0')}';
}

/// Prévia do canal em foco: vídeo pequeno (depois de 1 s parado) e o guia.
class LivePreview extends ConsumerStatefulWidget {
  const LivePreview({super.key, required this.channel, this.paused = false});
  final Channel? channel;

  /// Player abrindo: sem vídeo; ao voltar, espera 1 s de novo.
  final bool paused;

  @override
  ConsumerState<LivePreview> createState() => _LivePreviewState();
}

class _LivePreviewState extends ConsumerState<LivePreview> {
  Timer? _wait;

  /// Canal cujo vídeo pode tocar (já esperou o tempo).
  String? _readyUrl;
  String? _failedUrl;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  bool? _onTop;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    // Voltou de outra tela (player, busca): espera o foco parar de novo.
    if (_onTop == false && onTop) _restart();
    _onTop = onTop;
  }

  @override
  void didUpdateWidget(LivePreview old) {
    super.didUpdateWidget(old);
    if (old.channel?.url != widget.channel?.url ||
        old.paused != widget.paused) {
      _restart();
    }
  }

  void _restart() {
    _wait?.cancel();
    _readyUrl = null;
    // Falha pode ter sido passageira: tenta de novo ao voltar ao canal.
    _failedUrl = null;
    if (widget.paused) return;
    final url = widget.channel?.url;
    if (url == null) return;
    _wait = Timer(kPreviewDelay, () {
      if (mounted) setState(() => _readyUrl = url);
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.channel;
    if (c == null) return const SizedBox.shrink();
    // Player, busca ou diálogo por cima: a prévia para.
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    final playing =
        onTop && !widget.paused && _readyUrl == c.url && _failedUrl != c.url;

    final guide = ref.watch(epgProvider).value;
    final now = ref.watch(clockProvider)();
    final current = guide?.nowFor(c.url, now);
    final upcoming = guide?.upcomingFor(c.url, now, 3) ?? const [];

    final video = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        color: Brand.surface,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (playing)
              ref.read(livePreviewVideoProvider)(c, () {
                if (mounted) setState(() => _failedUrl = c.url);
              })
            else
              Center(child: ChannelLogo(channel: c, size: 72)),
            if (playing)
              Positioned(
                left: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE63946),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'AO VIVO',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, box) {
        // Altura livre (coluna que rola): tudo, com a sinopse.
        if (!box.hasBoundedHeight) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(aspectRatio: 16 / 9, child: video),
              ..._info(c, current, now, description: true),
              if (upcoming.isNotEmpty) ...[
                const SizedBox(height: 16),
                ..._upcoming(upcoming),
              ],
            ],
          );
        }
        // Altura limitada (TV 960x540): vídeo até metade da altura, sinopse
        // só se sobrar espaço e "A seguir" com quantos couberem — nada
        // fica cortado no pé da tela.
        final videoH = (box.maxWidth * 9 / 16).clamp(0.0, box.maxHeight * 0.5);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: videoH, width: videoH * 16 / 9, child: video),
            ..._info(c, current, now, description: box.maxHeight >= 620),
            Expanded(
              child: LayoutBuilder(
                builder: (context, rest) {
                  const header = 16.0 + _headerHeight;
                  final fit = ((rest.maxHeight - header) / _rowHeight).floor();
                  if (upcoming.isEmpty || fit < 1) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 16),
                      ..._upcoming(upcoming.take(fit).toList()),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  static const _dim = TextStyle(color: Brand.textSecondary, fontSize: 13);
  static const _headerHeight = 22.0;
  static const _rowHeight = 22.0;

  /// Canal (número e nome) e o programa de agora.
  List<Widget> _info(
    Channel c,
    Programme? current,
    DateTime now, {
    required bool description,
  }) => [
    const SizedBox(height: 12),
    Row(
      children: [
        Text(
          '${c.number}',
          style: const TextStyle(
            color: Brand.textSecondary,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            c.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
    const SizedBox(height: 6),
    if (current == null)
      const Text('Sem programação no guia', style: _dim)
    else ...[
      Text(
        current.title,
        maxLines: description ? 2 : 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 4),
      Text(
        '${hhmm(current.start)}–${hhmm(current.stop)} · '
        '${remainingLabel(current.stop.difference(now))}',
        style: _dim,
      ),
      const SizedBox(height: 6),
      LinearProgressIndicator(
        value: progressOf(current, now),
        minHeight: 3,
        color: Brand.accent,
        backgroundColor: Colors.white12,
      ),
      if (description && current.description != null) ...[
        const SizedBox(height: 10),
        Text(
          current.description!,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: _dim.copyWith(height: 1.35),
        ),
      ],
    ],
  ];

  /// "A seguir" e os próximos programas, um por linha.
  List<Widget> _upcoming(List<Programme> list) => [
    const SizedBox(
      height: _headerHeight,
      child: Text(
        'A seguir',
        style: TextStyle(
          color: Brand.textDisabled,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    for (final p in list)
      SizedBox(
        height: _rowHeight,
        child: Row(
          children: [
            SizedBox(width: 52, child: Text(hhmm(p.start), style: _dim)),
            Expanded(
              child: Text(
                p.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
  ];
}

/// Vídeo mpv do canal; avisa erro se falhar ou não mostrar imagem a tempo.
class _MpvPreview extends ConsumerStatefulWidget {
  const _MpvPreview({super.key, required this.channel, required this.onError});
  final Channel channel;
  final VoidCallback onError;

  @override
  ConsumerState<_MpvPreview> createState() => _MpvPreviewState();
}

class _MpvPreviewState extends ConsumerState<_MpvPreview> {
  late final ActivePreview _active = ref.read(activePreviewProvider);
  bool _released = false;
  PlaybackPrefs _prefs = PlaybackPrefs.defaults;
  late final Player _player = _openPlayer();
  late final VideoController _video = VideoController(
    _player,
    configuration: videoControllerConfig(
      ref.read(playbackPrefsProvider).value?.decoder ?? VideoDecoder.hardware,
    ),
  );
  final List<StreamSubscription<Object?>> _subs = [];
  Timer? _timeout;
  bool _started = false;

  /// Para o vídeo e libera o mpv (o player em tela cheia espera isto).
  Future<void> _release() async {
    if (_released) return;
    _released = true;
    _timeout?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    // Já liberado (app fechando): stop num player solto falharia.
    try {
      await _player.stop();
    } catch (_) {}
    await OpenPlayers.instance.release(_player);
  }

  @override
  void initState() {
    super.initState();
    _active.register(_release);
    _subs.add(
      _player.stream.width.listen((w) {
        if ((w ?? 0) > 0) _started = true;
      }),
    );
    _subs.add(_player.stream.error.listen((_) => _fail()));
    _timeout = Timer(_previewTimeout, () {
      if (!_started) _fail();
    });
    final c = widget.channel;
    final headers = <String, String>{
      if (c.userAgent != null) 'User-Agent': c.userAgent!,
      if (c.referrer != null) 'Referer': c.referrer!,
    };
    // Lido agora: depois dos awaits o widget pode já ter saído da árvore.
    final check = ref.read(streamCheckProvider);
    ref
        .read(playbackPrefsProvider.future)
        .then((p) async {
          if (mounted) setState(() => _prefs = p);
          await applyPlayback(_player, p, live: true);
        })
        .catchError((Object _) {})
        .then((_) async {
          if (_released) return;
          // Vídeo protegido (DRM) derruba o mpv: a prévia fica só no logo.
          if (await check.isUnsupported(c)) {
            _fail();
            return;
          }
          if (_released) return;
          await _player.open(
            Media(c.url, httpHeaders: headers.isEmpty ? null : headers),
          );
        })
        .catchError((Object _) => _fail());
  }

  void _fail() {
    if (mounted) widget.onError();
  }

  @override
  void dispose() {
    _active.unregister(_release);
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Video(
    controller: _video,
    controls: NoVideoControls,
    fit: videoFit(_prefs),
  );
}

/// Player novo, registrado para ser liberado antes de o app fechar.
Player _openPlayer() {
  final p = Player();
  OpenPlayers.instance.add(p, p.dispose);
  return p;
}
