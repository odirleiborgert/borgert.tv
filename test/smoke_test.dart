import 'package:bbox/app/brand.dart';
import 'package:bbox/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('app usa marca e tema escuro com destaque', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: BboxApp(home: Scaffold(body: BrandLogo())),
      ),
    );
    // Logotipo D: "Borgert" + telinha com ".TV".
    expect(find.text('Borgert'), findsOneWidget);
    expect(find.text('.TV'), findsOneWidget);
    expect(Brand.name, 'Borgert.TV');
    expect(
      find.bySemanticsLabel('Borgert.TV'),
      findsOneWidget,
      reason: 'leitor de tela lê o nome inteiro',
    );
    final ctx = tester.element(find.byType(BrandLogo));
    expect(Theme.of(ctx).colorScheme.primary, Brand.accent);
    expect(Theme.of(ctx).brightness, Brightness.dark);
  });
}
