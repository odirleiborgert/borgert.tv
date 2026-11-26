import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'app/brand.dart';
import 'app/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(const ProviderScope(child: BboxApp()));
}

class BboxApp extends StatelessWidget {
  const BboxApp({super.key, this.home});

  /// Tela inicial; null = decide entre adicionar lista e ao vivo.
  final Widget? home;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: Brand.name,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: home ?? const Scaffold(body: Center(child: BrandLogo(size: 48))),
      );
}
