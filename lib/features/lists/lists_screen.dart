import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/providers.dart';
import '../../app/watch_providers.dart';
import '../../core/playlist_loader.dart';
import '../../core/storage.dart';
import '../../app/profile_providers.dart';
import '../../widgets/focusable_tile.dart';
import '../onboarding/welcome_screen.dart';
import '../parental/parental_card.dart';
import '../parental/pin_dialog.dart';
import '../profiles/profiles_manage_screen.dart';

/// As duas listas: canais e filmes e séries.
class ListsScreen extends StatelessWidget {
  const ListsScreen({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: const [
      _ListCard(kind: PlaylistKind.channels),
      SizedBox(height: 16),
      _ListCard(kind: PlaylistKind.vod),
      SizedBox(height: 16),
      _ClearHistory(),
      SizedBox(height: 16),
      _ProfilesCard(),
      SizedBox(height: 16),
      ParentalCard(),
      SizedBox(height: 24),
      Text(
        'Este produto usa a API do TMDB, mas não é endossado nem certificado pelo TMDB.',
        style: TextStyle(color: Brand.textDisabled, fontSize: 12),
      ),
    ],
  );
}

String _two(int n) => n.toString().padLeft(2, '0');

String _origin(SavedPlaylist p) {
  if (p.xtream case final x?) return x.label;
  if (p.isFile) {
    final name = p.source.split(RegExp(r'[\\/]')).last;
    return 'arquivo: $name';
  }
  final uri = Uri.tryParse(p.source);
  return 'link: ${uri == null ? p.source : '${uri.host}${uri.path}'}';
}

class _ListCard extends ConsumerStatefulWidget {
  const _ListCard({required this.kind});
  final PlaylistKind kind;

  @override
  ConsumerState<_ListCard> createState() => _ListCardState();
}

class _ListCardState extends ConsumerState<_ListCard> {
  bool _busy = false;
  String? _error;

  bool get _isChannels => widget.kind == PlaylistKind.channels;
  String get _title => _isChannels ? 'Canais' : 'Filmes e séries';
  PlaylistNotifier get _notifier =>
      ref.read(playlistsProvider(widget.kind).notifier);

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on PlaylistLoadException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reimport(SavedPlaylist p) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['m3u', 'm3u8'],
    );
    final path = files.isEmpty ? null : files.first.path;
    if (path == null) return;
    await _run(() => _notifier.addFromFile(path, epgUrl: p.epgUrl));
  }

  Future<void> _confirmRemove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          _isChannels
              ? 'Remover a lista de canais?'
              : 'Remover a lista de filmes e séries?',
        ),
        content: Text(
          _isChannels
              ? 'Os canais, o guia e o último canal saem deste aparelho.'
              : 'Os filmes e séries saem deste aparelho.',
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (ok == true) await _notifier.remove();
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(playlistsProvider(widget.kind)).value;
    const dim = TextStyle(color: Brand.textSecondary);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Brand.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _isChannels ? Icons.live_tv : Icons.movie_outlined,
                color: Brand.accent,
              ),
              const SizedBox(width: 10),
              Text(_title, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 10),
          if (p == null) ...[
            const Text('Nenhuma lista', style: dim),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => openAddPlaylist(context, widget.kind),
              child: const Text('Adicionar'),
            ),
          ] else ...[
            Text(
              _origin(p),
              style: dim,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text('${p.channels.length} ${_isChannels ? 'canais' : 'títulos'}'),
            Text(
              'atualizada ${_two(p.updatedAt.day)}/${_two(p.updatedAt.month)} '
              '${_two(p.updatedAt.hour)}:${_two(p.updatedAt.minute)}',
              style: dim,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            if (_busy)
              const Row(
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text('Atualizando…'),
                ],
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    onPressed: p.isFile
                        ? () => _reimport(p)
                        : () => _run(_notifier.reload),
                    child: Text(p.isFile ? 'Importar de novo' : 'Atualizar'),
                  ),
                  OutlinedButton(
                    onPressed: () => openAddPlaylist(context, widget.kind),
                    child: const Text('Trocar'),
                  ),
                  TextButton(
                    onPressed: _confirmRemove,
                    child: const Text('Remover'),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

/// Apaga onde parou em filmes e episódios (favoritos ficam).
class _ClearHistory extends ConsumerWidget {
  const _ClearHistory();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      icon: const Icon(Icons.history),
      label: const Text('Limpar histórico'),
      onPressed: () async {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Apagar o histórico de filmes e séries?'),
            content: const Text(
              'Some o Continuar assistindo e as marcas de episódios vistos. '
              'Favoritos ficam.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Apagar'),
              ),
            ],
          ),
        );
        if (ok == true) await ref.read(watchHistoryProvider.notifier).clear();
      },
    ),
  );
}

/// Entrada para gerenciar os perfis da casa.
class _ProfilesCard extends ConsumerWidget {
  const _ProfilesCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(profilesProvider).value?.profiles.length ?? 1;
    return FocusableTile(
      onSelect: () async {
        if (!await confirmParentalPin(
              context,
              ref,
              title: 'Gerenciar perfis',
            ) ||
            !context.mounted) {
          return;
        }
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const ProfilesManageScreen()),
        );
      },
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.people_outline),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Perfis', style: TextStyle(fontSize: 18)),
                  Text(
                    n == 1
                        ? '1 perfil · crie um para cada pessoa da casa'
                        : '$n perfis · criar, renomear e apagar',
                    style: const TextStyle(color: Brand.textSecondary),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}
