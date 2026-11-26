import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/brand.dart';
import '../app/ui_scale.dart';

/// Item selecionável por mouse, teclado e controle remoto, com foco visível.
class FocusableTile extends StatefulWidget {
  const FocusableTile({
    super.key,
    required this.child,
    required this.onSelect,
    this.autofocus = false,
    this.onFocused,
    this.focusNode,
    this.selected = false,
    this.focusScale = 1.03,
    this.radius,
    this.showBackground = true,
  });

  final Widget child;
  final VoidCallback onSelect;
  final bool autofocus;
  final VoidCallback? onFocused;
  final FocusNode? focusNode;

  /// Marca o item como ativo (ex.: categoria escolhida), mesmo sem foco.
  final bool selected;

  /// Quanto cresce com foco (capas ~1.08, linhas ~1.03).
  final double focusScale;
  final BorderRadius? radius;

  /// Fundo verde-água suave com foco (capas não usam: só borda e sombra).
  final bool showBackground;

  @override
  State<FocusableTile> createState() => _FocusableTileState();
}

class _FocusableTileState extends State<FocusableTile> {
  bool _focused = false;

  static final _selectKeys = {
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.gameButtonA,
  };

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onFocusChange: (f) {
        setState(() => _focused = f);
        if (f) {
          widget.onFocused?.call();
          Scrollable.ensureVisible(
            context,
            alignment: 0.5,
            duration: const Duration(milliseconds: 120),
          );
        }
      },
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent && _selectKeys.contains(event.logicalKey)) {
          widget.onSelect();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onSelect,
        child: AnimatedScale(
          scale: _focused ? widget.focusScale : 1.0,
          duration: Brand.fast,
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: Brand.fast,
            decoration: BoxDecoration(
              color: _focused && widget.showBackground
                  ? Brand.accent.withValues(alpha: 0.14)
                  : widget.selected
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.transparent,
              borderRadius: widget.radius ?? BorderRadius.circular(10),
              border: Border.all(
                color: _focused ? Brand.accent : Colors.transparent,
                width: UiScale.of(context).isTv ? 3 : 2,
              ),
              boxShadow: _focused
                  ? const [
                      BoxShadow(
                        color: Color(0x99000000),
                        blurRadius: 18,
                        offset: Offset(0, 8),
                      ),
                    ]
                  : const [],
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
