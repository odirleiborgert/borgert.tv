import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/parental_providers.dart';
import '../../app/providers.dart';
import '../../app/vod_providers.dart';
import '../../core/parental.dart';
import 'pin_dialog.dart';

/// Categorias adultas encontradas nas listas (canais, filmes e séries).
final adultGroupsProvider = FutureProvider<List<String>>((ref) async {
  final channels = (await ref.watch(playlistProvider.future))?.channels;
  final vod = await ref.watch(rawVodCatalogProvider.future);
  final seen = <String>{};
  return [
    for (final g in [
      ...?channels?.map((c) => c.group),
      ...?vod?.movieGroups,
      ...?vod?.seriesGroups,
    ])
      if (seen.add(g) && isAdultGroup(g)) g,
  ];
});

/// Cartão "Controle parental" da tela Listas.
class ParentalCard extends ConsumerWidget {
  const ParentalCard({super.key});

  Future<void> _enable(BuildContext context, WidgetRef ref) async {
    final pin = await createPin(context);
    if (pin != null) await ref.read(parentalProvider.notifier).enable(pin);
  }

  Future<void> _toggleShow(
    BuildContext context,
    WidgetRef ref,
    bool unlocked,
  ) async {
    final u = ref.read(adultUnlockedProvider.notifier);
    if (unlocked) {
      u.lock();
      return;
    }
    final pin = await askPin(context, title: 'Mostrar conteúdo adulto');
    if (pin == null || !context.mounted) return;
    if (!u.unlock(pin)) showWrongPin(context);
  }

  Future<void> _changePin(BuildContext context, WidgetRef ref) async {
    final old = await askPin(context, title: 'Senha atual');
    if (old == null || !context.mounted) return;
    final p = ref.read(parentalProvider.notifier);
    if (!p.check(old)) {
      showWrongPin(context);
      return;
    }
    final next = await createPin(context);
    if (next != null) await p.changePin(old, next);
  }

  Future<void> _disable(BuildContext context, WidgetRef ref) async {
    final pin = await askPin(context, title: 'Desligar o controle parental');
    if (pin == null || !context.mounted) return;
    if (!await ref.read(parentalProvider.notifier).disable(pin) &&
        context.mounted) {
      showWrongPin(context);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(parentalProvider).value?.enabled ?? false;
    final unlocked = ref.watch(adultUnlockedProvider);
    final groups = ref.watch(adultGroupsProvider).value ?? const [];
    final n = groups.length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.lock_outline),
                SizedBox(width: 16),
                Text('Controle parental', style: TextStyle(fontSize: 18)),
              ],
            ),
            const SizedBox(height: 8),
            if (!enabled)
              const Text(
                'Desligado · esconde as categorias adultas com uma senha',
                style: TextStyle(color: Brand.textSecondary),
              )
            else ...[
              Text(
                n == 0
                    ? 'Nenhuma categoria adulta encontrada'
                    : n == 1
                    ? '1 categoria oculta'
                    : '$n categorias ocultas',
                style: const TextStyle(color: Brand.textSecondary),
              ),
              if (n > 0)
                Text(
                  groups.length > 8
                      ? '${groups.take(8).join(' · ')} …'
                      : groups.join(' · '),
                  style: const TextStyle(color: Brand.textDisabled),
                ),
              if (unlocked)
                const Text(
                  'Conteúdo adulto visível até fechar o app ou trocar de perfil',
                  style: TextStyle(color: Brand.accent),
                ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!enabled)
                  FilledButton(
                    onPressed: () => _enable(context, ref),
                    child: const Text('Ligar'),
                  )
                else ...[
                  FilledButton(
                    onPressed: () => _toggleShow(context, ref, unlocked),
                    child: Text(
                      unlocked
                          ? 'Esconder conteúdo adulto'
                          : 'Mostrar conteúdo adulto',
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => _changePin(context, ref),
                    child: const Text('Trocar senha'),
                  ),
                  OutlinedButton(
                    onPressed: () => _disable(context, ref),
                    child: const Text('Desligar'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
