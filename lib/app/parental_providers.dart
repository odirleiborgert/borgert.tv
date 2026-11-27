import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/channel.dart';
import '../core/parental.dart';
import 'profile_providers.dart';
import 'providers.dart';

/// Controle parental da casa (arquivo compartilhado entre perfis).
final parentalProvider =
    AsyncNotifierProvider<ParentalNotifier, ParentalSettings>(
      ParentalNotifier.new,
    );

class ParentalNotifier extends AsyncNotifier<ParentalSettings> {
  @override
  Future<ParentalSettings> build() async =>
      (await ref.read(storageProvider.future)).loadParental();

  ParentalSettings get _current => state.value ?? ParentalSettings.off;

  bool check(String pin) => _current.check(pin);

  /// Liga o bloqueio com a senha nova (4 dígitos).
  Future<void> enable(String pin) async {
    if (!isValidPin(pin)) throw ArgumentError.value(pin, 'pin');
    await future;
    await _save(ParentalSettings.off.withPin(pin));
  }

  /// Desliga; false se a senha está errada.
  Future<bool> disable(String pin) async {
    await future;
    if (!check(pin)) return false;
    ref.read(adultUnlockedProvider.notifier).lock();
    await _save(ParentalSettings.off);
    return true;
  }

  /// Troca a senha; false se a atual está errada ou a nova é inválida.
  Future<bool> changePin(String old, String next) async {
    await future;
    if (!check(old) || !isValidPin(next)) return false;
    await _save(ParentalSettings.off.withPin(next));
    return true;
  }

  Future<void> _save(ParentalSettings p) async {
    state = AsyncData(p);
    await (await ref.read(storageProvider.future)).saveParental(p);
  }
}

/// Conteúdo adulto liberado com a senha; volta a bloquear ao trocar de perfil
/// (e ao fechar o app: não é guardado).
final adultUnlockedProvider = NotifierProvider<AdultUnlockedNotifier, bool>(
  AdultUnlockedNotifier.new,
);

class AdultUnlockedNotifier extends Notifier<bool> {
  @override
  bool build() {
    // Qualquer troca (inclusive Principal → escolha → Principal) bloqueia.
    ref.watch(effectiveProfileIdProvider);
    ref.watch(activeProfileProvider);
    return false;
  }

  bool unlock(String pin) {
    if (ref.read(parentalProvider.notifier).check(pin)) state = true;
    return state;
  }

  void lock() => state = false;
}

/// O perfil em uso é infantil.
final activeProfileIsKidsProvider = Provider<bool>((ref) {
  final id = ref.watch(effectiveProfileIdProvider);
  return ref.watch(
    profilesProvider.select((a) => a.value?.byId(id)?.kids ?? false),
  );
});

/// O que dá para ver agora. Sem saber o estado do bloqueio, esconde adulto.
final contentRuleProvider = Provider<ContentRule>((ref) {
  if (ref.watch(activeProfileIsKidsProvider)) return ContentRule.kidsOnly;
  final parental = ref.watch(parentalProvider).value;
  if (parental == null) return ContentRule.noAdult;
  if (!parental.enabled || ref.watch(adultUnlockedProvider)) {
    return ContentRule.all;
  }
  return ContentRule.noAdult;
});

/// Canais da lista que o perfil em uso pode ver.
final channelsProvider = FutureProvider<List<Channel>>((ref) async {
  final p = await ref.watch(playlistProvider.future);
  await ref.watch(parentalProvider.future);
  final rule = ref.watch(contentRuleProvider);
  return filterChannels(p?.channels ?? const [], rule);
});
