import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Recebe as teclas do player.
class PlayerKeyScope extends StatelessWidget {
  const PlayerKeyScope({
    super.key,
    required this.onKey,
    required this.child,
    this.focusNode,
  });
  final bool Function(LogicalKeyboardKey key) onKey;
  final Widget child;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: focusNode,
    autofocus: true,
    onKeyEvent: (_, e) => e is KeyDownEvent && onKey(e.logicalKey)
        ? KeyEventResult.handled
        : KeyEventResult.ignored,
    child: child,
  );
}
