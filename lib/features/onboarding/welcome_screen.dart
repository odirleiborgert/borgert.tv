import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../core/storage.dart';
import 'add_playlist_screen.dart';

Future<void> openAddPlaylist(BuildContext context, PlaylistKind kind) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddPlaylistScreen(kind: kind, popOnDone: true),
      ),
    );

/// Primeira execução: nenhuma lista ainda.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Image.asset(
                      'assets/icon/icon.png',
                      width: 96,
                      height: 96,
                      errorBuilder: (_, _, _) => const SizedBox(),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Center(child: BrandLogo(size: 56)),
                const SizedBox(height: 20),
                const Text(
                  'Bem-vindo! Adicione a sua lista de canais, a de filmes e séries, '
                  'ou as duas. Elas ficam guardadas neste aparelho.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                FilledButton(
                  autofocus: true,
                  onPressed: () =>
                      openAddPlaylist(context, PlaylistKind.channels),
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('Adicionar lista de canais'),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => openAddPlaylist(context, PlaylistKind.vod),
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('Adicionar lista de filmes e séries'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
