import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Altura da barra de abas (antes da escala de TV).
const kTopBarHeight = 64.0;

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
