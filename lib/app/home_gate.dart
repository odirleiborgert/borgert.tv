import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/onboarding/welcome_screen.dart';
import 'brand.dart';
import 'main_shell.dart';
import 'providers.dart';

/// Tela inicial: sem nenhuma lista → boas-vindas; senão as abas.
class HomeGate extends ConsumerWidget {
  const HomeGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final channels = ref.watch(playlistProvider);
    final vod = ref.watch(vodPlaylistProvider);
    if (channels.isLoading || vod.isLoading) {
      return const Scaffold(body: Center(child: BrandLogo(size: 48)));
    }
    final hasChannels = channels.value != null;
    if (!hasChannels && vod.value == null) return const WelcomeScreen();
    return MainShell(initialTab: hasChannels ? 0 : 1);
  }
}
