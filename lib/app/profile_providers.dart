import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/profiles.dart';
import 'providers.dart';
import 'watch_providers.dart';

/// Perfis da casa (em `profiles.json` na pasta principal).
final profileStoreProvider = FutureProvider<ProfileStore>(
  (ref) async => ProfileStore(await ref.watch(baseDirProvider.future)),
);

final profilesProvider = AsyncNotifierProvider<ProfilesNotifier, ProfileList>(
  ProfilesNotifier.new,
);

class ProfilesNotifier extends AsyncNotifier<ProfileList> {
  Future<ProfileStore> get _store => ref.read(profileStoreProvider.future);

  @override
  Future<ProfileList> build() async =>
      (await ref.watch(profileStoreProvider.future)).load();

  Future<void> _save(ProfileList l) async {
    state = AsyncData(l);
    await (await _store).save(l);
  }

  /// Novo perfil; null se o nome é vazio ou já há [kMaxProfiles].
  Future<Profile?> add(String name, int avatar, {bool kids = false}) async {
    final current = state.value ?? await future;
    final next = current.add(name, avatar, kids: kids);
    if (next == null) return null;
    // Criou o 2º perfil de dentro do app: continua no perfil em uso (senão
    // "Quem está assistindo?" tomaria o lugar das abas no meio do uso).
    if (current.profiles.length == 1 &&
        ref.read(activeProfileProvider) == null) {
      await ref
          .read(activeProfileProvider.notifier)
          .select(current.profiles.first.id);
    }
    await _save(next);
    return next.profiles.last;
  }

  Future<void> edit(String id, {String? name, int? avatar, bool? kids}) async =>
      _save(
        (state.value ?? await future).update(
          id,
          name: name,
          avatar: avatar,
          kids: kids,
        ),
      );

  /// Apaga o perfil e os dados pessoais dele (nunca o último).
  Future<void> remove(String id) async {
    final current = state.value ?? await future;
    if (current.profiles.length <= 1 || current.byId(id) == null) return;
    final next = current.remove(id);
    // Perfil em uso (com 2+ perfis: o escolhido ou, sem escolha, o Principal).
    final inUse = ref.read(activeProfileProvider) ?? kMainProfileId;
    if (inUse == id) {
      // Grava o pendente e espera a fila do perfil antes de apagar, senão
      // uma gravação atrasada recriaria os arquivos dele.
      final old = await ref.read(storageProvider.future);
      await ref.read(watchHistoryProvider.notifier).flush();
      await old.idle;
      ref.read(activeProfileProvider.notifier).signOut();
    }
    await _save(next);
    await (await _store).deleteData(id);
  }
}

/// Perfil escolhido nesta abertura do app; null = ninguém escolheu ainda
/// (os dados vêm do perfil Principal).
final activeProfileProvider = NotifierProvider<ActiveProfileNotifier, String?>(
  ActiveProfileNotifier.new,
);

class ActiveProfileNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  Future<void> select(String id) async => state = id;

  /// Volta para "Quem está assistindo?".
  void signOut() => state = null;
}

/// Perfil cujos dados estão em uso: o escolhido; sem escolha, o único perfil
/// (que pode não ser o Principal, se ele foi apagado); senão o Principal.
final effectiveProfileIdProvider = Provider<String>((ref) {
  final active = ref.watch(activeProfileProvider);
  if (active != null) return active;
  final only = ref.watch(
    profilesProvider.select(
      (a) => a.value?.profiles.length == 1 ? a.value!.profiles.first.id : null,
    ),
  );
  return only ?? kMainProfileId;
});
