import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../widgets/focusable_tile.dart';
import 'player_keys.dart';
import 'vod_controls.dart';

/// Botão da fileira de baixo (Áudio, Legendas, Versão…).
class VodMenuButton {
  const VodMenuButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });
  final IconData icon;
  final String label;

  /// Pode abrir um menu: enquanto ele está aberto a barra não some.
  final Future<void> Function(BuildContext context) onPressed;
}

/// Quanto tempo a barra fica na tela sem ninguém mexer.
const kVodHideAfter = Duration(seconds: 5);

/// Buscas seguidas (segurando a tecla) somam a partir do último alvo.
const _seekChain = Duration(milliseconds: 1500);

/// Controles do player de filmes e séries pelo controle remoto, teclado,
/// mouse e toque. Não toca nada: só avisa pelos callbacks.
///
/// Barra escondida: OK pausa/continua, ← → voltam/avançam (segurando, o
/// passo cresce), ↑ ↓ mostram a barra, Voltar sai.
/// Barra na tela: ← → andam entre os botões, ↑ vai à linha do tempo (lá ← →
/// buscam), OK aciona, Voltar esconde a barra.
/// Quando a barra some, o foco volta para o player: nunca fica perdido.
class VodOverlay extends StatefulWidget {
  const VodOverlay({
    super.key,
    required this.title,
    this.subtitle,
    this.badge,
    required this.position,
    required this.duration,
    required this.playing,
    required this.onPlay,
    required this.onPause,
    required this.onSeek,
    required this.onExit,
    this.onFullscreen,
    this.onNextEpisode,
    this.onMute,
    this.menus = const [],
    this.skipLabel,
    this.onSkip,
    this.blocked = false,
    this.keepVisible = false,
  });

  final String title;
  final String? subtitle;

  /// Versão tocando (Dublado, Legendado…), no canto.
  final String? badge;

  final Duration position;
  final Duration duration;
  final bool playing;
  final VoidCallback onPlay;
  final VoidCallback onPause;
  final ValueChanged<Duration> onSeek;

  /// Sair do player (Voltar com a barra escondida ou pausado).
  final VoidCallback onExit;
  final VoidCallback? onFullscreen;
  final VoidCallback? onNextEpisode;
  final VoidCallback? onMute;
  final List<VodMenuButton> menus;

  /// Botão "Pular abertura…" (null = sem botão).
  final String? skipLabel;
  final VoidCallback? onSkip;

  /// Outro aviso tem as teclas (próximo episódio): não reage a nada.
  final bool blocked;

  /// Não esconde a barra (vídeo que falhou ao abrir, acabou…).
  final bool keepVisible;

  @override
  State<VodOverlay> createState() => VodOverlayState();
}

class VodOverlayState extends State<VodOverlay> {
  final _root = FocusNode(debugLabel: 'vod-player');
  final _playBtn = FocusNode(debugLabel: 'vod-play');
  final _timeline = FocusNode(debugLabel: 'vod-timeline');
  final _skipBtn = FocusNode(debugLabel: 'vod-skip');

  bool _visible = true;
  Timer? _hideTimer;

  /// Um menu (Áudio, Legendas…) está aberto por cima.
  bool _menuOpen = false;

  /// Alvo da última busca e quando foi (para somar buscas seguidas).
  Duration? _seekTarget;
  DateTime? _seekAt;

  bool get visible => _visible;

  @override
  void initState() {
    super.initState();
    // Abre com a barra e o foco no ⏯ (OK pausa de primeira).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.blocked) _playBtn.requestFocus();
    });
    _scheduleHide();
    FocusManager.instance.addListener(_onFocusMoved);
  }

  /// O botão focado sumiu (ex.: Sincronia ao desligar a legenda) e o foco
  /// caiu na tela: devolve ao player, senão nenhuma tecla chegaria aqui.
  void _onFocusMoved() {
    final f = FocusManager.instance.primaryFocus;
    if (f is! FocusScopeNode || widget.blocked) return;
    if (!_root.ancestors.contains(f)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || FocusManager.instance.primaryFocus != f) return;
      (_visible ? _playBtn : _root).requestFocus();
    });
  }

  @override
  void didUpdateWidget(VodOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    if (old.playing && !widget.playing) _show(stay: true);
    if (!old.playing && widget.playing) _scheduleHide();
    if (old.blocked && !widget.blocked) {
      // O aviso saiu: o foco volta para o player.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) (_visible ? _playBtn : _root).requestFocus();
      });
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusMoved);
    _hideTimer?.cancel();
    _root.dispose();
    _playBtn.dispose();
    _timeline.dispose();
    _skipBtn.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- barra

  bool get _canHide =>
      widget.playing && !widget.keepVisible && !_menuOpen && !widget.blocked;

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(kVodHideAfter, _autoHide);
  }

  void _autoHide() {
    if (!mounted || !_visible) return;
    if (!_canHide) return; // volta a contar quando tocar de novo
    final f = FocusManager.instance.primaryFocus;
    // Foco fora do player (outra tela por cima): só esconde, sem roubar.
    if (f != null && !_isMine(f)) {
      setState(() => _visible = false);
      return;
    }
    // Foco num botão de menu: a pessoa está escolhendo, espera mais.
    final calm = f == null || f == _root || f == _playBtn || f == _timeline;
    if (!calm) {
      _scheduleHide();
      return;
    }
    _hide();
  }

  bool _isMine(FocusNode f) {
    for (FocusNode? n = f; n != null; n = n.parent) {
      if (n == _root) return true;
    }
    return false;
  }

  /// Mostra a barra; [focus] leva o foco para lá (senão fica onde está).
  void _show({FocusNode? focus, bool stay = false}) {
    if (!_visible) setState(() => _visible = true);
    if (focus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) focus.requestFocus();
      });
    }
    if (stay) {
      _hideTimer?.cancel();
    } else {
      _scheduleHide();
    }
  }

  void _hide() {
    _hideTimer?.cancel();
    setState(() => _visible = false);
    _root.requestFocus();
  }

  /// Foco dentro da barra (num botão ou na linha do tempo).
  bool get _focusInBar {
    final f = FocusManager.instance.primaryFocus;
    return _visible && f != null && f != _root && _isMine(f);
  }

  // ---------------------------------------------------------------- ações

  void _togglePause() => widget.playing ? widget.onPause() : widget.onPlay();

  void _seekBy(Duration delta) {
    final now = DateTime.now();
    final chained =
        _seekAt != null &&
        _seekTarget != null &&
        now.difference(_seekAt!) < _seekChain;
    var target = (chained ? _seekTarget! : widget.position) + delta;
    if (target < Duration.zero) target = Duration.zero;
    if (widget.duration > Duration.zero && target > widget.duration) {
      target = widget.duration;
    }
    setState(() {
      _seekTarget = target;
      _seekAt = now;
    });
    widget.onSeek(target);
  }

  /// Tempo mostrado: durante buscas seguidas, o alvo (o player demora a
  /// chegar lá e a barra ficaria pulando para trás).
  Duration get _shownPosition {
    if (_seekAt != null &&
        _seekTarget != null &&
        DateTime.now().difference(_seekAt!) < _seekChain) {
      return _seekTarget!;
    }
    return widget.position;
  }

  Future<void> _runMenu(VodMenuButton b, BuildContext ctx) async {
    final focused = FocusManager.instance.primaryFocus;
    setState(() => _menuOpen = true);
    _hideTimer?.cancel();
    try {
      await b.onPressed(ctx);
    } finally {
      if (mounted) {
        setState(() => _menuOpen = false);
        _scheduleHide();
        if (focused != null && focused.context != null) {
          focused.requestFocus();
        }
      }
    }
  }

  void _back() {
    if (_visible && _canHide) {
      _hide();
    } else {
      widget.onExit();
    }
  }

  // ---------------------------------------------------------------- teclas

  /// Teclas que sobem até o player (o foco pode estar num botão da barra).
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (widget.blocked) return KeyEventResult.ignored;
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final key = e.logicalKey;
    final repeat = e is KeyRepeatEvent;
    if (_visible && !repeat) _scheduleHide();

    final action = actionForVod(key);
    // Teclas de mídia e de atalho valem em qualquer lugar.
    switch (action) {
      case PlayerAction.togglePause:
        if (repeat) return KeyEventResult.handled;
        _togglePause();
        _show();
        return KeyEventResult.handled;
      case PlayerAction.play:
        widget.onPlay();
        _show();
        return KeyEventResult.handled;
      case PlayerAction.pause:
        widget.onPause();
        _show(stay: true);
        return KeyEventResult.handled;
      case PlayerAction.showControls:
        _show(focus: _focusInBar ? null : _playBtn);
        return KeyEventResult.handled;
      case PlayerAction.back:
        if (!repeat) _back();
        return KeyEventResult.handled;
      case PlayerAction.toggleFullscreen:
        widget.onFullscreen?.call();
        return KeyEventResult.handled;
      case PlayerAction.mute:
        widget.onMute?.call();
        return KeyEventResult.handled;
      case PlayerAction.nextEpisode:
        widget.onNextEpisode?.call();
        return KeyEventResult.handled;
      default:
        break;
    }

    final rewind = key == LogicalKeyboardKey.mediaRewind;
    final forward = key == LogicalKeyboardKey.mediaFastForward;
    if (rewind || forward) {
      _seekKey(forward: forward, repeats: _repeats(e));
      return KeyEventResult.handled;
    }

    // Barra com o foco num botão: setas e OK são da navegação normal.
    if (_focusInBar) return KeyEventResult.ignored;

    final left = key == LogicalKeyboardKey.arrowLeft;
    final right = key == LogicalKeyboardKey.arrowRight;
    if (left || right) {
      _seekKey(forward: right, repeats: _repeats(e));
      _show(focus: _visible ? null : _timeline);
      return KeyEventResult.handled;
    }
    if (isOkKey(key)) {
      if (repeat) return KeyEventResult.handled;
      if (widget.skipLabel != null && widget.onSkip != null) {
        widget.onSkip!();
      } else {
        _togglePause();
      }
      _show(focus: _playBtn);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      _show(focus: _playBtn);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  int _repeats(KeyEvent e) => e is KeyRepeatEvent ? _repeatCount + 1 : 0;
  int _repeatCount = 0;

  void _seekKey({required bool forward, required int repeats}) {
    _repeatCount = repeats;
    final step = seekStepFor(repeats);
    _seekBy(forward ? step : -step);
    _show();
  }

  /// Linha do tempo com foco: ← → buscam, OK pausa.
  KeyEventResult _onTimelineKey(FocusNode node, KeyEvent e) {
    if (widget.blocked || e is KeyUpEvent) return KeyEventResult.ignored;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      _seekKey(
        forward: key == LogicalKeyboardKey.arrowRight,
        repeats: _repeats(e),
      );
      return KeyEventResult.handled;
    }
    if (isOkKey(key) && e is KeyDownEvent) {
      _togglePause();
      _show();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---------------------------------------------------------------- tela

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Com o aviso do próximo episódio, voltar sai do player.
        widget.blocked ? widget.onExit() : _back();
      },
      child: Focus(
        focusNode: _root,
        autofocus: true,
        onKeyEvent: _onKey,
        child: MouseRegion(
          onHover: (_) => _show(),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => _visible && _canHide ? _hide() : _show(),
            onDoubleTap: widget.onFullscreen,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (widget.skipLabel case final label?)
                  Positioned(
                    right: 32,
                    bottom: _visible ? 210 : 48,
                    child: _SkipButton(
                      focusNode: _skipBtn,
                      label: label,
                      onPressed: widget.onSkip,
                    ),
                  ),
                if (_visible && !widget.blocked) ...[
                  Positioned(top: 16, left: 16, right: 16, child: _topBar()),
                  Positioned(
                    left: 24,
                    right: 24,
                    bottom: 24,
                    child: _bottomBar(context),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar() => Row(
    children: [
      _BarButton(
        icon: Icons.arrow_back,
        tooltip: 'Voltar',
        onPressed: widget.onExit,
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (widget.subtitle != null)
              Text(
                widget.subtitle!,
                style: const TextStyle(color: Brand.textSecondary),
              ),
          ],
        ),
      ),
      if (widget.badge != null)
        Text(widget.badge!, style: const TextStyle(color: Brand.accent)),
    ],
  );

  Widget _bottomBar(BuildContext context) {
    final pos = _shownPosition;
    final total = widget.duration.inMilliseconds;
    final value = total > 0
        ? (pos.inMilliseconds / total).clamp(0.0, 1.0)
        : 0.0;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: Brand.background.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Timeline(
            focusNode: _timeline,
            onKeyEvent: _onTimelineKey,
            value: value,
            enabled: total > 0,
            label:
                '${formatDuration(pos)} / ${formatDuration(widget.duration)}',
            onSeek: (v) =>
                widget.onSeek(Duration(milliseconds: (v * total).round())),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _BarButton(
                  icon: Icons.replay_10,
                  tooltip: 'Voltar 10 s',
                  onPressed: () => _seekBy(-const Duration(seconds: 10)),
                ),
                _BarButton(
                  focusNode: _playBtn,
                  icon: widget.playing ? Icons.pause : Icons.play_arrow,
                  tooltip: widget.playing ? 'Pausar' : 'Continuar',
                  big: true,
                  onPressed: () {
                    _togglePause();
                    _show();
                  },
                ),
                _BarButton(
                  icon: Icons.forward_10,
                  tooltip: 'Avançar 10 s',
                  onPressed: () => _seekBy(const Duration(seconds: 10)),
                ),
                const SizedBox(width: 16),
                for (final b in widget.menus)
                  Builder(
                    builder: (ctx) => _BarButton(
                      icon: b.icon,
                      label: b.label,
                      onPressed: () => _runMenu(b, ctx),
                    ),
                  ),
                if (widget.onNextEpisode != null)
                  _BarButton(
                    icon: Icons.skip_next,
                    label: 'Próximo episódio',
                    onPressed: widget.onNextEpisode!,
                  ),
                if (widget.onFullscreen != null)
                  _BarButton(
                    icon: Icons.fullscreen,
                    tooltip: 'Tela cheia',
                    onPressed: widget.onFullscreen!,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Botão da barra: ícone (e texto), com foco bem visível na TV.
class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.icon,
    required this.onPressed,
    this.label,
    this.tooltip,
    this.focusNode,
    this.big = false,
  });
  final IconData icon;
  final String? label;
  final String? tooltip;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final child = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: label == null ? 10 : 14,
        vertical: 8,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: big ? 40 : 28),
          if (label != null) ...[
            const SizedBox(width: 8),
            Text(label!, style: const TextStyle(fontSize: 16)),
          ],
        ],
      ),
    );
    final tile = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: FocusableTile(
        focusNode: focusNode,
        focusScale: 1.08,
        onSelect: onPressed,
        child: child,
      ),
    );
    final tip = tooltip ?? label;
    return tip == null ? tile : Tooltip(message: tip, child: tile);
  }
}

/// Linha do tempo: arrastar com mouse/toque, ← → com o controle.
class _Timeline extends StatefulWidget {
  const _Timeline({
    required this.focusNode,
    required this.onKeyEvent,
    required this.value,
    required this.enabled,
    required this.label,
    required this.onSeek,
  });
  final FocusNode focusNode;
  final FocusOnKeyEventCallback onKeyEvent;
  final double value;
  final bool enabled;
  final String label;
  final ValueChanged<double> onSeek;

  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: widget.focusNode,
    onKeyEvent: widget.onKeyEvent,
    onFocusChange: (f) => setState(() => _focused = f),
    child: AnimatedContainer(
      duration: Brand.fast,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _focused ? Colors.white : Colors.transparent,
          width: 2,
        ),
      ),
      child: Row(
        children: [
          Text(widget.label, style: const TextStyle(fontSize: 16)),
          Expanded(
            child: ExcludeFocus(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  thumbShape: RoundSliderThumbShape(
                    enabledThumbRadius: _focused ? 10 : 6,
                  ),
                  trackHeight: _focused ? 6 : 4,
                ),
                child: Slider(
                  value: widget.value,
                  onChanged: widget.enabled ? widget.onSeek : null,
                  activeColor: Brand.accent,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// "Pular abertura" e afins: branco, grande, alcançável pelo controle.
class _SkipButton extends StatelessWidget {
  const _SkipButton({
    required this.focusNode,
    required this.label,
    required this.onPressed,
  });
  final FocusNode focusNode;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FocusableTile(
    focusNode: focusNode,
    focusScale: 1.06,
    onSelect: onPressed ?? () {},
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.skip_next, color: Colors.black),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              color: Colors.black,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}
