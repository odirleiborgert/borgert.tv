import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'app/brand.dart';
import 'app/fullscreen.dart';
import 'app/open_players.dart';
import 'app/home_gate.dart';
import 'app/theme.dart';
import 'app/ui_scale.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final tv = await detectTvDevice();
  runApp(ProviderScope(child: BboxApp(tvDevice: tv)));
}

/// Navigator raiz (o ExitGuard sabe se o voltar fecha o app).
final rootNavigatorKey = GlobalKey<NavigatorState>();

class BboxApp extends StatelessWidget {
  const BboxApp({super.key, this.home, this.tvDevice = false});

  /// Tela inicial; null = decide entre adicionar lista e ao vivo.
  final Widget? home;

  /// Rodando numa Android TV / TV Box.
  final bool tvDevice;

  @override
  Widget build(BuildContext context) =>
      ExitGuard(navigatorKey: rootNavigatorKey, child: _app());

  Widget _app() => MaterialApp(
    navigatorKey: rootNavigatorKey,
    title: Brand.name,
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    builder: (context, child) => UiScaleScope(
      scale: UiScale.resolve(
        width: MediaQuery.sizeOf(context).width,
        tvDevice: tvDevice,
      ),
      // F11 em qualquer tela: app inteiro em tela cheia (e volta).
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.f11):
              WindowFullscreen.toggleApp,
        },
        child: child ?? const SizedBox(),
      ),
    ),
    home: home ?? const HomeGate(),
  );
}
