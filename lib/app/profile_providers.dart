import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/profiles.dart';
import '../core/storage.dart';
import 'providers.dart';

/// Perfis da casa (em `profiles.json` na pasta principal).
final profilesProvider = AsyncNotifierProvider<ProfilesNotifier, ProfileList>(
  ProfilesNotifier.new,
);

class ProfilesNotifier extends AsyncNotifier<ProfileList> {
  Future<ProfileStore> get _store async =>
      ProfileStore(await ref.read(baseDirProvider.future));

  @override
  Future<ProfileList> build() async =>
      ProfileStore(await ref.watch(baseDirProvider.future)).load();

  Future<void> _save(ProfileList l) async {
    state = AsyncData(l);
    await (await _store).save(l);
  }

  /// Novo perfil; null se o nome é vazio ou já há [kMaxProfiles].
  Future<Profile?> add(String name, int avatar) async {
    final next = (state.value ?? await future).add(name, avatar);
    if (next == null) return null;
    await _save(next);
    return next.profiles.last;
  }

  Future<void> edit(String id, {String? name, int? avatar}) async => _save(
    (state.value ?? await future).update(id, name: name, avatar: avatar),
  );

  /// Apaga o perfil e os dados pessoais dele (nunca o último).
  Future<void> remove(String id) async {
    final current = state.value ?? await future;
    if (current.profiles.length <= 1 || current.byId(id) == null) return;
    final next = current.remove(id);
    final active = ref.read(activeProfileProvider);
    if (active == id) ref.read(activeProfileProvider.notifier).signOut();
    await _save(next);
    final base = await ref.read(baseDirProvider.future);
    await Storage(
      base,
      profileDir: profileDirFor(base, id),
    ).deleteProfileData();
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
