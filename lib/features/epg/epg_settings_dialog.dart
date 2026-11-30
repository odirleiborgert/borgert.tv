import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';

import '../../app/epg_provider.dart';
import '../../app/providers.dart';
import 'epg_format.dart';

Future<void> showEpgSettingsDialog(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const EpgSettingsDialog(),
);

class EpgSettingsDialog extends StatelessWidget {
  const EpgSettingsDialog({super.key});

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Guia de programação'),
    content: const SizedBox(
      width: 480,
      child: EpgSettingsPanel(autofocus: true),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
    ],
  );
}

/// Endereço do guia, estado e botões (no diálogo e na seção de Ajustes).
class EpgSettingsPanel extends ConsumerStatefulWidget {
  const EpgSettingsPanel({
    super.key,
    this.autofocus = false,
    this.arrowShortcuts = true,
  });
  final bool autofocus;

  /// ↑/↓ saem do campo (no diálogo). Em Ajustes quem cuida das setas é a tela.
  final bool arrowShortcuts;

  @override
  ConsumerState<EpgSettingsPanel> createState() => _EpgSettingsPanelState();
}

class _EpgSettingsPanelState extends ConsumerState<EpgSettingsPanel> {
  late final _url = TextEditingController(text: _initialUrl());

  /// O guia do servidor Xtream leva a senha: o campo fica vazio.
  String _initialUrl() {
    final p = ref.read(playlistProvider).value;
    final x = p?.xtream;
    if (x != null && p?.epgUrl == x.epgUrl) return '';
    return p?.epgUrl ?? '';
  }

  bool _working = false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _saveAndRefresh() async {
    setState(() => _working = true);
    final playlist = ref.read(playlistProvider.notifier);
    final epg = ref.read(epgProvider.notifier);
    await playlist.setEpgUrl(_url.text);
    final usesServer = ref.read(playlistProvider).value?.xtream != null;
    if (_url.text.trim().isNotEmpty || usesServer) await epg.refresh();
    if (mounted) setState(() => _working = false);
  }

  Future<void> _refresh() async {
    setState(() => _working = true);
    await ref.read(epgProvider.notifier).refresh();
    if (mounted) setState(() => _working = false);
  }

  @override
  Widget build(BuildContext context) {
    final guide = ref.watch(epgProvider).value;
    final notifier = ref.watch(epgProvider.notifier);
    final String status;
    if (_working || notifier.refreshing) {
      status = 'Atualizando o guia…';
    } else if (notifier.lastError != null) {
      status = notifier.lastError!;
    } else if (guide != null) {
      status =
          '${guide.channelCount} canais com guia · atualizado ${hhmm(guide.fetchedAt)}';
    } else {
      status = 'Nenhum guia carregado';
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Endereço de um guia no formato XMLTV (.xml ou .xml.gz). '
          'Em branco, o guia fica desligado.',
        ),
        const SizedBox(height: 12),
        // Setas saem do campo (controle remoto); Enter salva.
        Shortcuts(
          shortcuts: widget.arrowShortcuts
              ? const {
                  SingleActivator(LogicalKeyboardKey.arrowDown):
                      NextFocusIntent(),
                  SingleActivator(LogicalKeyboardKey.arrowUp):
                      PreviousFocusIntent(),
                }
              : const {},
          child: TextField(
            controller: _url,
            autofocus: widget.autofocus,
            enabled: !_working,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _saveAndRefresh(),
            decoration: const InputDecoration(
              labelText: 'Endereço do guia',
              helperText: 'Mais de um guia: separe os endereços por vírgula',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(status, style: const TextStyle(color: Brand.textSecondary)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: _working ? null : _refresh,
              child: const Text('Atualizar agora'),
            ),
            FilledButton(
              onPressed: _working ? null : _saveAndRefresh,
              child: const Text('Salvar e atualizar'),
            ),
          ],
        ),
      ],
    );
  }
}
