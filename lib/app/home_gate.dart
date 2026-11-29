import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/onboarding/welcome_screen.dart';
import '../features/profiles/profile_picker_screen.dart';
import 'brand.dart';
import 'main_shell.dart';
import 'profile_providers.dart';
import 'providers.dart';
import 'vod_providers.dart';

/// Tela inicial: sem nenhuma lista → boas-vindas; senão as abas.
class HomeGate extends ConsumerWidget {
  const HomeGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 2+ perfis e ninguém escolhido nesta abertura: "Quem está assistindo?".
    // Sem lista de perfis legível (erro), segue como perfil único.
    final profiles = ref.watch(profilesProvider);
    final active = ref.watch(activeProfileProvider);
    if (profiles.isLoading) {
      return const Scaffold(body: Center(child: BrandLogo(size: 48)));
    }
    final list = profiles.value;
    if (list != null &&
        list.profiles.length >= 2 &&
        (active == null || list.byId(active) == null)) {
      // As listas são da casa (iguais em todo perfil): já carrega enquanto a
      // pessoa escolhe — com lista enorme isso leva minutos na TV Box.
      ref.listen(playlistProvider, (_, _) {});
      ref.listen(rawVodCatalogProvider, (_, _) {});
      return const ProfilePickerScreen();
    }
    // Não espera a lista de filmes e séries: abre as abas já com os canais,
    // e o catálogo entra quando ficar pronto (minuto na TV Box com lista
    // enorme). Já começa a carregá-lo, mesmo abrindo no Ao vivo.
    ref.listen(rawVodCatalogProvider, (_, _) {});
    final channels = ref.watch(playlistProvider);
    final hasVod = ref.watch(hasVodListProvider);
    if (channels.isLoading || !hasVod.hasValue) {
      return const Scaffold(body: Center(child: BrandLogo(size: 48)));
    }
    final vod = hasVod.value ?? false;
    if (channels.value == null && !vod) return const WelcomeScreen();
    // Sem filmes e séries o Início fica quase vazio: abre no Ao vivo.
    return MainShell(initialTab: vod ? 0 : 1);
  }
}
