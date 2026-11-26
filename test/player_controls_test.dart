import 'package:bbox/features/player/player_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('botões chamam as ações (mouse/toque)', (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerControls(
            onBack: () => calls.add('back'),
            onPrevious: () => calls.add('prev'),
            onNext: () => calls.add('next'),
            onList: () => calls.add('list'),
            onFullscreen: () => calls.add('full'),
          ),
        ),
      ),
    );
    for (final tip in [
      'Voltar',
      'Canal anterior',
      'Próximo canal',
      'Lista de canais',
      'Tela cheia',
    ]) {
      await tester.tap(find.byTooltip(tip));
    }
    expect(calls, ['back', 'prev', 'next', 'list', 'full']);
  });
}
