import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/profile_providers.dart';
import '../../core/profiles.dart';
import '../../widgets/back_on_esc.dart';
import '../../widgets/focusable_tile.dart';
import 'profile_avatar.dart';

/// Criar, renomear, trocar o desenho e apagar perfis.
class ProfilesManageScreen extends ConsumerWidget {
  const ProfilesManageScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref, int count) async {
    final r = await showProfileDialog(context, avatar: count % kAvatarCount);
    if (r == null) return;
    await ref.read(profilesProvider.notifier).add(r.$1, r.$2, kids: r.$3);
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, Profile p) async {
    final r = await showProfileDialog(context, profile: p, avatar: p.avatar);
    if (r == null) return;
    await ref
        .read(profilesProvider.notifier)
        .edit(p.id, name: r.$1, avatar: r.$2, kids: r.$3);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Profile p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Apagar o perfil "${p.name}"?'),
        content: const Text(
          'O Continuar assistindo, os favoritos e os canais recentes dele '
          'serão apagados. As listas continuam.',
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(profilesProvider.notifier).remove(p.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(profilesProvider).value?.profiles ?? const [];
    final canDelete = profiles.length > 1;
    return BackOnEsc(
      child: Scaffold(
        appBar: AppBar(title: const Text('Gerenciar perfis')),
        body: FocusTraversalGroup(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              for (var i = 0; i < profiles.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: FocusableTile(
                          autofocus: i == 0,
                          onSelect: () => _edit(context, ref, profiles[i]),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Row(
                              children: [
                                ProfileAvatar(
                                  avatar: profiles[i].avatar,
                                  size: 48,
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Text(
                                    profiles[i].name,
                                    style: const TextStyle(fontSize: 18),
                                  ),
                                ),
                                const Icon(
                                  Icons.edit,
                                  color: Brand.textSecondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (canDelete) ...[
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Apagar perfil',
                          onPressed: () => _delete(context, ref, profiles[i]),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              if (profiles.length < kMaxProfiles)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: () => _add(context, ref, profiles.length),
                    icon: const Icon(Icons.add),
                    label: const Text('Adicionar perfil'),
                  ),
                )
              else
                const Text(
                  'Limite de 10 perfis.',
                  style: TextStyle(color: Brand.textSecondary),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nome e desenho; null = cancelado.
/// Nome, desenho e se é infantil; null se cancelou.
Future<(String, int, bool)?> showProfileDialog(
  BuildContext context, {
  Profile? profile,
  required int avatar,
}) => showDialog<(String, int, bool)>(
  context: context,
  builder: (_) => _ProfileDialog(profile: profile, avatar: avatar),
);

class _ProfileDialog extends StatefulWidget {
  const _ProfileDialog({this.profile, required this.avatar});
  final Profile? profile;
  final int avatar;

  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late final _name = TextEditingController(text: widget.profile?.name ?? '');
  late int _avatar = widget.avatar;
  late bool _kids = widget.profile?.kids ?? false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.text.trim().isEmpty) return;
    Navigator.pop(context, (_name.text, _avatar, _kids));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.profile == null ? 'Novo perfil' : 'Editar perfil'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              maxLength: kMaxProfileName,
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Nome'),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < kAvatarCount; i++)
                  FocusableTile(
                    selected: i == _avatar,
                    focusScale: 1.08,
                    onSelect: () => setState(() => _avatar = i),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Opacity(
                        opacity: i == _avatar ? 1 : 0.55,
                        child: ProfileAvatar(avatar: i, size: 52),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _kids,
              onChanged: (v) => setState(() => _kids = v ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Perfil infantil'),
              subtitle: const Text('Só mostra desenhos e conteúdo infantil'),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _name.text.trim().isEmpty ? null : _save,
        child: const Text('Salvar'),
      ),
    ],
  );
}
