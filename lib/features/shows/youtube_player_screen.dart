import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../app/brand.dart';
import '../../app/open_players.dart';
import '../../core/shows/show_link.dart';

/// Quem está embutindo o player (o YouTube exige; sem isso: erro 152/153).
/// Para app, a identidade é o nome do pacote.
const kYoutubeEmbedReferer = 'https://com.bbox.app/';

/// O WebView da TV Box se apresenta como TV e o YouTube manda a interface de
/// TV: pede a página comum do Chrome de celular.
const _mobileChromeUa =
    'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/158.0.0.0 Mobile Safari/537.36';

/// Quanto tempo a barra fica na tela depois da última tecla.
const _hideAfter = Duration(seconds: 4);

/// De quanto em quanto tempo lê o estado do player.
const _pollEvery = Duration(milliseconds: 500);

/// Sem imagem nem erro depois disso: desiste e abre no app do YouTube.
const _openTimeout = Duration(seconds: 25);

/// Quanto ← / → andam no vídeo.
const _seekStep = 10.0;

/// Página do player embutido oficial do YouTube para o link: vídeo (dentro
/// da playlist, se houver) ou a playlist desde o começo.
Uri youtubeEmbedUri(ShowLink link) {
  final v = link.videoId, l = link.playlistId;
  return Uri.https('www.youtube.com', '/embed/${v ?? 'videoseries'}', {
    'autoplay': '1',
    'controls': '0',
    'playsinline': '1',
    'rel': '0',
    'iv_load_policy': '3',
    'hl': 'pt',
    'enablejsapi': '1',
    'origin': 'https://com.bbox.app',
    'list': ?l,
  });
}

/// Estado do player lido da página.
class EmbedState {
  const EmbedState({
    this.ready = false,
    this.position = 0,
    this.duration = 0,
    this.paused = true,
    this.ended = false,
    this.error = '',
    this.title = '',
    this.index = -1,
    this.count = 0,
    this.ad = false,
  });

  factory EmbedState.fromJson(Map<String, dynamic> j) => EmbedState(
    ready: j['ready'] == true,
    position: (j['t'] as num?)?.toDouble() ?? 0,
    duration: (j['d'] as num?)?.toDouble() ?? 0,
    paused: j['paused'] != false,
    ended: j['ended'] == true,
    error: (j['err'] as String?) ?? '',
    title: (j['title'] as String?) ?? '',
    index: (j['idx'] as num?)?.toInt() ?? -1,
    count: (j['n'] as num?)?.toInt() ?? 0,
    ad: j['ad'] == true,
  );

  /// Lê o resultado de runJavaScriptReturningResult (no Android vem a
  /// string do JSON entre aspas). Null se não der para ler.
  static EmbedState? parse(Object raw) {
    try {
      var text = raw is String ? raw : raw.toString();
      if (text.startsWith('"')) text = jsonDecode(text) as String;
      return EmbedState.fromJson(jsonDecode(text) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  EmbedState copyWith({bool? paused}) => EmbedState(
    ready: ready,
    position: position,
    duration: duration,
    paused: paused ?? this.paused,
    ended: ended,
    error: error,
    title: title,
    index: index,
    count: count,
    ad: ad,
  );

  final bool ready;
  final double position;
  final double duration;
  final bool paused;
  final bool ended;

  /// Mensagem de erro do player (vídeo bloqueado, indisponível…).
  final String error;
  final String title;
  final int index;
  final int count;

  /// Anúncio do YouTube passando.
  final bool ad;
}

/// Lê o estado do player embutido (o vídeo e a API do movie_player).
const _stateJs = '''
(function(){
  var v=document.querySelector('video');
  var p=document.getElementById('movie_player');
  var err='';
  var es=document.querySelectorAll('.ytp-error,[class*="error"],[class*="Error"]');
  for(var i=0;i<es.length;i++){
    var t=(es[i].innerText||'').trim();
    if(es[i].offsetParent!==null && t){err=t.substring(0,120);break;}
  }
  var pl=(p&&p.getPlaylist)?p.getPlaylist():null;
  var vd=(p&&p.getVideoData)?p.getVideoData():null;
  return JSON.stringify({
    ready: !!v && v.readyState>0,
    t: v?v.currentTime:0,
    d: (v&&isFinite(v.duration))?v.duration:0,
    paused: v?v.paused:true,
    ended: v?v.ended:false,
    err: err,
    title: vd?(vd.title||''):'',
    idx: (p&&p.getPlaylistIndex)?p.getPlaylistIndex():-1,
    n: pl?pl.length:0,
    ad: !!(p&&p.classList&&p.classList.contains('ad-showing'))
  });
})()''';

/// Chama um método do movie_player (playVideo, seekTo…).
String _call(String method, [String args = '']) =>
    "(function(){var p=document.getElementById('movie_player');"
    "if(p&&p.$method){p.$method($args);}})()";

/// "1:02:03" / "4:05".
String clockLabel(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

String _clock(double seconds) =>
    clockLabel(Duration(milliseconds: (seconds * 1000).round()));

/// Vídeo ou playlist do YouTube tocando dentro do app, na página do player
/// embutido oficial do YouTube (a mesma que os sites usam). Os controles são
/// nossos, pelo controle remoto: OK pausa, ←/→ 10 s, ↑/↓ vídeo
/// anterior/próximo da playlist, voltar sai.
///
/// Vídeo que o dono não deixa tocar fora do YouTube (ou que não abre):
/// chama [onUnplayable] (o app abre no app do YouTube) e fecha.
class YoutubePlayerScreen extends StatefulWidget {
  const YoutubePlayerScreen({
    super.key,
    required this.link,
    required this.title,
    required this.onUnplayable,
  });
  final ShowLink link;
  final String title;
  final Future<void> Function() onUnplayable;

  @override
  State<YoutubePlayerScreen> createState() => _YoutubePlayerScreenState();
}

class _YoutubePlayerScreenState extends State<YoutubePlayerScreen> {
  late final WebViewController _web = _buildController();
  final _focus = FocusNode(debugLabel: 'youtube');

  EmbedState _s = const EmbedState();
  bool _everPlayed = false;
  bool _barVisible = true;
  Timer? _hideTimer;
  Timer? _poll;
  Timer? _openTimer;
  bool _leaving = false;

  /// Posição pedida por ←/→ até o player alcançar (a barra não pula).
  double? _seekTarget;

  WebViewController _buildController() {
    final c = WebViewController();
    final platform = c.platform;
    if (platform is AndroidWebViewController) {
      // Começa a tocar sozinho (sem toque na tela).
      platform.setMediaPlaybackRequiresUserGesture(false);
    }
    c
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setUserAgent(_mobileChromeUa)
      ..setNavigationDelegate(
        NavigationDelegate(
          // Fica na página do player (links para o site do YouTube não
          // abrem aqui dentro).
          onNavigationRequest: (r) =>
              r.url.contains('/embed/') || r.url == 'about:blank'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ),
      )
      ..loadRequest(
        youtubeEmbedUri(widget.link),
        headers: const {'Referer': kYoutubeEmbedReferer},
      );
    return c;
  }

  @override
  void initState() {
    super.initState();
    videoOnScreen(true);
    _poll = Timer.periodic(_pollEvery, (_) => _readState());
    _openTimer = Timer(_openTimeout, () {
      if (!_everPlayed) _unplayable();
    });
    _showBar();
  }

  Future<void> _readState() async {
    if (!mounted || _leaving) return;
    final Object raw;
    try {
      raw = await _web.runJavaScriptReturningResult(_stateJs);
    } catch (_) {
      return; // página ainda carregando
    }
    final s = EmbedState.parse(raw);
    if (s == null || !mounted) return;
    if (s.error.isNotEmpty && !_everPlayed) {
      _unplayable();
      return;
    }
    final wasPaused = _s.paused;
    if (!s.paused && s.position > 0) _everPlayed = true;
    final target = _seekTarget;
    if (target != null && (s.position - target).abs() < 2) _seekTarget = null;
    setState(() => _s = s);
    if (s.paused && !wasPaused && _everPlayed && !s.ended) {
      _showBar(keep: true);
    } else if (!s.paused && wasPaused) {
      _showBar();
    }
    if (s.ended && widget.link.playlistId == null) _leave();
  }

  Future<void> _unplayable() async {
    if (_leaving) return;
    _leaving = true;
    _poll?.cancel();
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text(
          'Este vídeo não pode tocar aqui — abrindo no app do YouTube.',
        ),
      ),
    );
    final nav = Navigator.of(context);
    await widget.onUnplayable();
    if (mounted) nav.pop();
  }

  void _leave() {
    if (_leaving) return;
    _leaving = true;
    Navigator.of(context).pop();
  }

  void _showBar({bool keep = false}) {
    _hideTimer?.cancel();
    if (!_barVisible) setState(() => _barVisible = true);
    if (keep) return;
    _hideTimer = Timer(_hideAfter, () {
      if (mounted && !(_s.paused && _everPlayed)) {
        setState(() => _barVisible = false);
      }
    });
  }

  void _run(String js) => _web.runJavaScript(js).catchError((Object _) {});

  void _togglePlay() {
    final pause = !_s.paused;
    _run(_call(pause ? 'pauseVideo' : 'playVideo'));
    setState(() => _s = _s.copyWith(paused: pause));
    _showBar(keep: pause);
  }

  void _seek(double delta) {
    if (_s.ad) return; // anúncio: o YouTube não deixa pular assim
    _showBar();
    var target = (_seekTarget ?? _s.position) + delta;
    if (target < 0) target = 0;
    if (_s.duration > 0 && target > _s.duration - 1) target = _s.duration - 1;
    setState(() => _seekTarget = target);
    _run(_call('seekTo', '${target.toStringAsFixed(1)},true'));
  }

  void _step(bool next) {
    if (widget.link.playlistId == null) return;
    _showBar();
    _seekTarget = null;
    _run(_call(next ? 'nextVideo' : 'previousVideo'));
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowLeft ||
        k == LogicalKeyboardKey.mediaRewind) {
      _seek(-_seekStep);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight ||
        k == LogicalKeyboardKey.mediaFastForward) {
      _seek(_seekStep);
      return KeyEventResult.handled;
    }
    if (e is KeyRepeatEvent) return KeyEventResult.handled;
    if (k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.mediaPlayPause ||
        k == LogicalKeyboardKey.mediaPlay ||
        k == LogicalKeyboardKey.mediaPause) {
      _togglePlay();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown ||
        k == LogicalKeyboardKey.mediaTrackNext ||
        k == LogicalKeyboardKey.channelDown) {
      _step(true);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp ||
        k == LogicalKeyboardKey.mediaTrackPrevious ||
        k == LogicalKeyboardKey.channelUp) {
      _step(false);
      return KeyEventResult.handled;
    }
    // Outras teclas só mostram a barra (voltar segue para fechar a tela).
    _showBar();
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _poll?.cancel();
    _openTimer?.cancel();
    // Para o som já (o WebView pode demorar a ser destruído).
    _run(_call('stopVideo'));
    _web.loadRequest(Uri.parse('about:blank')).catchError((Object _) {});
    _focus.dispose();
    videoOnScreen(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loading = !_everPlayed;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // Celular: toque pausa/continua e mostra a barra.
          onTap: _togglePlay,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Sem foco nem toque: as teclas ficam com a tela.
              ExcludeFocus(child: IgnorePointer(child: _webView())),
              if (loading) const Center(child: CircularProgressIndicator()),
              if (_everPlayed && _s.paused && !_s.ended)
                const Center(child: Icon(Icons.pause_circle_filled, size: 96)),
              AnimatedOpacity(
                opacity: _barVisible ? 1 : 0,
                duration: Brand.normal,
                child: _bar(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Android: o WebView vai direto para a tela (Hybrid Composition), sem
  /// copiar cada quadro do vídeo para a imagem do Flutter (na TV Box a
  /// cópia ocupava mais da metade da CPU).
  Widget _webView() {
    final platform = _web.platform;
    if (platform is AndroidWebViewController) {
      return WebViewWidget.fromPlatformCreationParams(
        params: AndroidWebViewWidgetCreationParams(
          controller: platform,
          displayWithHybridComposition: true,
        ),
      );
    }
    return WebViewWidget(controller: _web);
  }

  Widget _bar() {
    final title = _s.title.isNotEmpty ? _s.title : widget.title;
    final total = _s.duration;
    final pos = (_seekTarget ?? _s.position).clamp(
      0.0,
      total > 0 ? total : 0.0,
    );
    final inList = _s.count > 0 && _s.index >= 0;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(32, 24, 32, 40),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xCC000000), Colors.transparent],
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_s.ad)
                const Padding(
                  padding: EdgeInsets.only(left: 12),
                  child: Text(
                    'Anúncio',
                    style: TextStyle(color: Brand.textSecondary),
                  ),
                )
              else if (inList)
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(
                    '${_s.index + 1} de ${_s.count}',
                    style: const TextStyle(color: Brand.textSecondary),
                  ),
                ),
            ],
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.fromLTRB(32, 40, 32, 24),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Color(0xCC000000), Colors.transparent],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(
                value: total > 0 ? pos / total : 0,
                minHeight: 4,
                color: Brand.accent,
                backgroundColor: Colors.white24,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(total > 0 ? '${_clock(pos)} / ${_clock(total)}' : ''),
                  const Spacer(),
                  Text(
                    widget.link.playlistId != null
                        ? 'OK pausa · ←/→ 10 s · ↑/↓ vídeo anterior/próximo'
                        : 'OK pausa · ←/→ 10 s',
                    style: const TextStyle(
                      color: Brand.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
