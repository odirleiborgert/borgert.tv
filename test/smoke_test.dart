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
    // Logotipo: "BORGERTFLIX" letra a letra (cada uma com contorno e
    // preenchimento) + telinha com ".TV".
    expect(Brand.wordmark, 'BORGERTFLIX');
    for (final l in ['B', 'O', 'F', 'L', 'I', 'X']) {
      expect(find.text(l), findsNWidgets(2));
    }
    expect(find.text('R'), findsNWidgets(4));
    expect(find.text('.TV'), findsOneWidget);
    expect(Brand.name, 'Borgertflix');
    expect(
      find.bySemanticsLabel('Borgertflix'),
      findsOneWidget,
      reason: 'leitor de tela lê o nome inteiro',
    );
    final ctx = tester.element(find.byType(BrandLogo));
    expect(Theme.of(ctx).colorScheme.primary, Brand.accent);
    expect(Theme.of(ctx).brightness, Brightness.dark);
  });
}
