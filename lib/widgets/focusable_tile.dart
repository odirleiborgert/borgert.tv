import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/brand.dart';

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
  });

  final Widget child;
  final VoidCallback onSelect;
  final bool autofocus;
  final VoidCallback? onFocused;
  final FocusNode? focusNode;

  /// Marca o item como ativo (ex.: categoria escolhida), mesmo sem foco.
  final bool selected;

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
          scale: _focused ? 1.03 : 1.0,
          duration: const Duration(milliseconds: 120),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            decoration: BoxDecoration(
              color: _focused
                  ? Brand.accent.withValues(alpha: 0.18)
                  : widget.selected
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _focused ? Brand.accent : Colors.transparent,
                width: 2,
              ),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
