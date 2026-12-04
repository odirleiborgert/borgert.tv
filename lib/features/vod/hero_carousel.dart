import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/hero_provider.dart';
import '../../app/ui_scale.dart';
import 'hero_banner.dart';

/// Tempo de cada destaque no carrossel do Início.
const kHeroInterval = Duration(seconds: 8);

const _fade = Duration(milliseconds: 600);

/// Destaque do Início: troca de título sozinho, com pontinhos embaixo.
/// Tecla no destaque ou mouse por cima seguram a troca; ← em Assistir e
/// → em "Mais informações" trocam na mão, e o foco segue o título novo.
class HeroCarousel extends StatefulWidget {
  const HeroCarousel({
    super.key,
    required this.picks,
    this.interval = kHeroInterval,
  });
  final List<HeroPick> picks;
  final Duration interval;

  @override
  State<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<HeroCarousel> {
  int _index = 0;

  /// Muda a cada troca: o banner que sai (ainda na transição) e o que entra
  /// nunca dividem chave nem nó de foco.
  int _serial = 0;
  FocusNode _play = FocusNode(debugLabel: 'hero-play-0');

  /// Nós de banners que já saíram: soltos quando a transição termina.
  final _retiring = <Timer, FocusNode>{};
  final _area = FocusNode(
    debugLabel: 'hero-area',
    canRequestFocus: false,
    skipTraversal: true,
  );
  Timer? _timer;
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _play.dispose();
    for (final MapEntry(key: t, value: n) in _retiring.entries) {
      t.cancel();
      n.dispose();
    }
    _area.dispose();
    super.dispose();
  }

  void _restart() {
    _timer?.cancel();
    if (_hover || widget.picks.length < 2) return;
    _timer = Timer(widget.interval, () => _go(_index + 1));
  }

  void _go(int to) {
    if (!mounted) return;
    final n = widget.picks.length;
    if (n == 0) return;
    final had = _area.hasFocus;
    setState(() {
      _index = (to % n + n) % n;
      _serial++;
      _retire(_play);
      _play = FocusNode(debugLabel: 'hero-play-$_serial');
    });
    if (had) {
      final node = _play;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && node == _play) node.requestFocus();
      });
    }
    _restart();
  }

  void _retire(FocusNode node) {
    late final Timer t;
    t = Timer(_fade * 2, () => _retiring.remove(t)?.dispose());
    _retiring[t] = node;
  }

  @override
  Widget build(BuildContext context) {
    final scale = UiScale.of(context);
    final picks = widget.picks;
    final pick = picks[_index.clamp(0, picks.length - 1)];
    final dotsHeight = picks.length > 1 ? scale(20) : 0.0;
    return MouseRegion(
      onEnter: (_) {
        _hover = true;
        _timer?.cancel();
      },
      onExit: (_) {
        _hover = false;
        _restart();
      },
      child: Focus(
        focusNode: _area,
        // Qualquer tecla aqui: a pessoa está decidindo, a contagem recomeça.
        onKeyEvent: (_, _) {
          _restart();
          return KeyEventResult.ignored;
        },
        child: Stack(
          children: [
            AnimatedSwitcher(
              duration: _fade,
              layoutBuilder: (current, previous) => Stack(
                children: [
                  // Banner que sai: só imagem, sem foco nem clique. Mesma
                  // moldura para todos, para o que sai não ser recriado.
                  for (final p in [...previous, ?current])
                    ExcludeFocus(
                      key: p.key,
                      excluding: p != current,
                      child: IgnorePointer(ignoring: p != current, child: p),
                    ),
                ],
              ),
              child: KeyedSubtree(
                key: ValueKey(_serial),
                child: HeroBanner(
                  key: ValueKey('hero:${pick.key}'),
                  pick: pick,
                  autofocus: _serial == 0,
                  focusNode: _play,
                  onPrev: picks.length > 1 ? () => _go(_index - 1) : null,
                  onNext: picks.length > 1 ? () => _go(_index + 1) : null,
                  bottomInset: dotsHeight,
                ),
              ),
            ),
            if (picks.length > 1)
              Positioned(
                left: scale.edge,
                bottom: scale(22),
                child: Row(
                  children: [
                    for (var i = 0; i < picks.length; i++)
                      GestureDetector(
                        key: ValueKey('hero-dot-$i'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _go(i),
                        child: Padding(
                          padding: EdgeInsets.all(scale(4)),
                          child: AnimatedContainer(
                            duration: Brand.normal,
                            width: i == _index ? scale(22) : scale(8),
                            height: scale(8),
                            decoration: BoxDecoration(
                              color: i == _index
                                  ? Brand.accent
                                  : Brand.textSecondary.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
