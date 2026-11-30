import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/providers.dart';
import '../../core/playlist_loader.dart';
import '../../core/storage.dart';
import '../../core/xtream.dart';
import '../../widgets/pick_list_file.dart';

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
  final _server = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();

  /// Login Xtream em vez de link M3U.
  bool _xtream = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _link.dispose();
    _epg.dispose();
    _server.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  bool get _isChannels => widget.kind == PlaylistKind.channels;
  bool get _isHighlights => widget.kind == PlaylistKind.highlights;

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

  void _submit() => _xtream ? _login() : _addLink();

  void _login() {
    if (_busy) return;
    _run(
      () => _notifier.addXtream(
        XtreamLogin(
          server: _server.text,
          username: _user.text,
          password: _pass.text,
        ),
        epgUrl: _typedEpg,
      ),
    );
  }

  void _setMode(bool xtream) {
    if (_busy || xtream == _xtream) return;
    setState(() {
      _xtream = xtream;
      _error = null;
    });
  }

  /// Campo de texto: setas ↑/↓ saem dele (essencial no controle remoto).
  Widget _field(
    TextEditingController c,
    String label, {
    String? hint,
    bool autofocus = false,
    bool obscure = false,
    TextInputType? keyboard,
  }) => Shortcuts(
    shortcuts: const {
      SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
      SingleActivator(LogicalKeyboardKey.arrowUp): PreviousFocusIntent(),
    },
    child: TextField(
      controller: c,
      autofocus: autofocus,
      enabled: !_busy,
      obscureText: obscure,
      autocorrect: !obscure,
      enableSuggestions: !obscure,
      keyboardType: keyboard,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submit(),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  Widget _modeButton(String label, bool xtream) {
    final on = _xtream == xtream;
    final child = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(label),
    );
    // Mesmo tipo de botão nos dois estados: o foco do controle não se perde.
    return Expanded(
      child: FilledButton(
        onPressed: () => _setMode(xtream),
        style: on
            ? null
            : FilledButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: Brand.textPrimary,
                side: const BorderSide(color: Brand.textDisabled),
              ),
        child: child,
      ),
    );
  }

  void _addLink() {
    if (_busy) return;
    _run(() => _notifier.addFromUrl(_link.text, epgUrl: _typedEpg));
  }

  Future<void> _pickFile() async {
    if (_busy) return;
    final path = await pickListFile(context);
    if (path == null || !mounted) return;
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
                    switch (widget.kind) {
                      PlaylistKind.channels => 'Lista de canais',
                      PlaylistKind.vod => 'Lista de filmes e séries',
                      PlaylistKind.highlights => 'Lista de destaques',
                    },
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _xtream
                        ? 'Entre com o servidor, usuário e senha que o seu '
                              'provedor enviou. Ficam guardados só neste aparelho.'
                        : 'Cole o link da sua lista M3U ou escolha o arquivo. '
                              'Ela fica guardada só neste aparelho.',
                    textAlign: TextAlign.center,
                  ),
                  if (_isHighlights) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Uma lista pequena (ex.: só os lançamentos) de onde '
                      'saem os destaques do Início, de Filmes e de Séries.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Brand.textSecondary),
                    ),
                  ],
                  const SizedBox(height: 20),
                  // Destaques: só M3U (link ou arquivo).
                  if (!_isHighlights) ...[
                    Row(
                      children: [
                        _modeButton('Link M3U', false),
                        const SizedBox(width: 12),
                        _modeButton('Login Xtream', true),
                      ],
                    ),
                    const SizedBox(height: 20),
                  ],
                  if (_xtream) ...[
                    _field(
                      _server,
                      'Servidor',
                      hint: 'http://servidor:porta',
                      keyboard: TextInputType.url,
                    ),
                    const SizedBox(height: 12),
                    _field(_user, 'Usuário'),
                    const SizedBox(height: 12),
                    _field(_pass, 'Senha', obscure: true),
                  ] else
                    _field(
                      _link,
                      'Link da lista (M3U)',
                      hint: 'http://… ou https://…',
                      autofocus: true,
                      keyboard: TextInputType.url,
                    ),
                  if (_isChannels) ...[
                    const SizedBox(height: 12),
                    _field(
                      _epg,
                      'Guia de programação (XMLTV, opcional)',
                      hint: _xtream
                          ? 'Deixe em branco para usar o do servidor'
                          : 'Deixe em branco para usar o da lista',
                      keyboard: TextInputType.url,
                    ),
                  ],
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
                    Column(
                      children: [
                        const CircularProgressIndicator(),
                        SizedBox(height: 8),
                        Text(_xtream ? 'Entrando…' : 'Lendo a lista…'),
                      ],
                    )
                  else ...[
                    FilledButton(
                      onPressed: _submit,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_xtream ? 'Entrar' : 'Adicionar lista'),
                      ),
                    ),
                    if (!_xtream) ...[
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
