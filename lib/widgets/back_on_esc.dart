import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Esc / Voltar do controle fecham a tela atual.
class BackOnEsc extends StatelessWidget {
  const BackOnEsc({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    void back() => Navigator.of(context).maybePop();
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): back,
        const SingleActivator(LogicalKeyboardKey.goBack): back,
        const SingleActivator(LogicalKeyboardKey.browserBack): back,
      },
      child: child,
    );
  }
}
