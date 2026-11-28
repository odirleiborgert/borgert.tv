import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'open_players.dart';

const _exitWindow = Duration(seconds: 2);

/// Sair com dois voltar em até 2 s: o primeiro só avisa.
class BackToExit {
  Timer? _armed;

  void press(BuildContext context) {
    if (_armed?.isActive ?? false) {
      _armed!.cancel();
      exitApp();
      return;
    }
    _armed = Timer(_exitWindow, () {});
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Aperte voltar de novo para sair'),
          duration: _exitWindow,
        ),
      );
  }

  void dispose() => _armed?.cancel();
}
