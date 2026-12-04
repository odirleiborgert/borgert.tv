import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Barra de abas com fundo escuro (o conteúdo rolou para baixo do destaque).
final topBarSolidProvider = NotifierProvider<TopBarSolid, bool>(
  TopBarSolid.new,
);

class TopBarSolid extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool v) {
    if (state != v) state = v;
  }
}
