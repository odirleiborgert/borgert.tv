import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/providers.dart';
import '../../core/playlist_loader.dart';
import '../../core/storage.dart';

class AddPlaylistScreen extends ConsumerStatefulWidget {
  const AddPlaylistScreen({
    super.key,
    this.kind = PlaylistKind.channels,
    this.popOnDone = false,
  });

  final PlaylistKind kind;

  /// Fecha a tela ao concluir (quando aberta a partir da tela Listas).
  final bool popOnDone;

  @override
  ConsumerState<AddPlaylistScreen> createState() => _AddPlaylistScreenState();
}

class _AddPlaylistScreenState extends ConsumerState<AddPlaylistScreen> {
  final _link = TextEditingController();
  final _epg = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _link.dispose();
    _epg.dispose();
    super.dispose();
  }

  bool get _isChannels => widget.kind == PlaylistKind.channels;

  PlaylistNotifier get _notifier =>
      ref.read(playlistsProvider(widget.kind).notifier);

  String? get _typedEpg => _isChannels ? _epg.text : null;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (widget.popOnDone && mounted) Navigator.of(context).pop();
    } on PlaylistLoadException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _addLink() {
    if (_busy) return;
    _run(() => _notifier.addFromUrl(_link.text, epgUrl: _typedEpg));
  }

  Future<void> _pickFile() async {
    if (_busy) return;
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['m3u', 'm3u8'],
    );
    final path = files.isEmpty ? null : files.first.path;
    if (path == null) return;
    await _run(() => _notifier.addFromFile(path, epgUrl: _typedEpg));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.popOnDone
          ? AppBar(backgroundColor: Colors.transparent)
          : null,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: FocusTraversalGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: BrandLogo(size: 56)),
                  const SizedBox(height: 16),
                  Text(
                    _isChannels
                        ? 'Lista de canais'
                        : 'Lista de filmes e séries',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Cole o link da sua lista M3U ou escolha o arquivo. '
                    'Ela fica guardada só neste aparelho.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  // Setas ↑/↓ saem do campo (essencial no controle remoto).
                  Shortcuts(
                    shortcuts: const {
                      SingleActivator(LogicalKeyboardKey.arrowDown):
                          NextFocusIntent(),
                      SingleActivator(LogicalKeyboardKey.arrowUp):
                          PreviousFocusIntent(),
                    },
                    child: TextField(
                      controller: _link,
                      autofocus: true,
                      enabled: !_busy,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addLink(),
                      decoration: const InputDecoration(
                        labelText: 'Link da lista (M3U)',
                        hintText: 'http://… ou https://…',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  if (_isChannels) const SizedBox(height: 12),
                  if (_isChannels)
                    Shortcuts(
                      shortcuts: const {
                        SingleActivator(LogicalKeyboardKey.arrowDown):
                            NextFocusIntent(),
                        SingleActivator(LogicalKeyboardKey.arrowUp):
                            PreviousFocusIntent(),
                      },
                      child: TextField(
                        controller: _epg,
                        enabled: !_busy,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _addLink(),
                        decoration: const InputDecoration(
                          labelText: 'Guia de programação (XMLTV, opcional)',
                          hintText: 'Deixe em branco para usar o da lista',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (_busy)
                    const Column(
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 8),
                        Text('Lendo a lista…'),
                      ],
                    )
                  else ...[
                    FilledButton(
                      onPressed: _addLink,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('Adicionar lista'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _pickFile,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('Escolher arquivo'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
