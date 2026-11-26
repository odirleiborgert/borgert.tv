import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/live/live_screen.dart';
import '../features/onboarding/add_playlist_screen.dart';
import 'brand.dart';
import 'providers.dart';

/// Decide a tela inicial: sem lista → adicionar; com lista → ao vivo.
class HomeGate extends ConsumerWidget {
  const HomeGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlist = ref.watch(playlistProvider);
    return switch (playlist) {
      AsyncData(value: final p?) => LiveScreen(key: ValueKey(p.updatedAt)),
      AsyncData() || AsyncError() => const AddPlaylistScreen(),
      _ => const Scaffold(body: Center(child: BrandLogo(size: 48))),
    };
  }
}
