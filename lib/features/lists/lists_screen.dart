import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter/services.dart';

import '../../app/brand.dart';
import '../../app/epg_provider.dart';
import '../../app/ui_scale.dart';
import '../../app/providers.dart';
import '../../app/watch_providers.dart';
import '../../core/playlist_loader.dart';
import '../../core/storage.dart';
import '../../app/playback_providers.dart';
import '../../app/profile_providers.dart';
import '../../core/playback_prefs.dart';
import '../../widgets/back_on_esc.dart';
import '../../widgets/focusable_tile.dart';
import '../../widgets/pick_list_file.dart';
import '../epg/epg_settings_dialog.dart';
import '../onboarding/welcome_screen.dart';
import '../parental/parental_card.dart';
import '../parental/pin_dialog.dart';
import '../profiles/profile_avatar.dart';
import '../profiles/profiles_manage_screen.dart';

/// Seções da aba Ajustes.
enum SettingsSection {
  lists('Minhas listas', Icons.playlist_play),
  guide('Guia de programação', Icons.event_note),
  playback('Reprodução', Icons.tune),
  profiles('Perfis', Icons.people_outline),
  parental('Controle parental', Icons.lock_outline),
  history('Histórico', Icons.history),
  about('Sobre', Icons.info_outline);

  const SettingsSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Aba Ajustes: menu de seções à esquerda, conteúdo à direita.
/// No celular o menu ocupa a tela e a seção abre por cima.
class ListsScreen extends ConsumerStatefulWidget {
  const ListsScreen({super.key, this.upTarget});

  /// Para onde ↑ sai do topo do menu ou do conteúdo (a engrenagem da barra).
  final FocusNode? upTarget;

  @override
  ConsumerState<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends ConsumerState<ListsScreen> {
  SettingsSection _section = SettingsSection.lists;

  /// Voltando do conteúdo com ←: o menu não troca de seção no caminho.
  bool _redirecting = false;
  late final _menuNodes = [
    for (final s in SettingsSection.values)
      FocusNode(debugLabel: 'ajustes-${s.name}'),
  ];

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusMoved);
    _contentNode.dispose();
    for (final n in _menuNodes) {
      n.dispose();
    }
    super.dispose();
  }

  void _openPage(SettingsSection s) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BackOnEsc(
        // Foco na página: Esc/Voltar chegam mesmo sem botões na seção.
        child: Focus(
          autofocus: true,
          child: Scaffold(
            appBar: AppBar(title: Text(s.label)),
            body: ListView(
              padding: const EdgeInsets.all(20),
              children: [_SectionBody(section: s)],
            ),
          ),
        ),
      ),
    ),
  );

  final _contentNode = FocusNode(
    debugLabel: 'ajustes-conteudo',
    canRequestFocus: false,
    skipTraversal: true,
  );
  FocusNode? _lastFocus;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocusMoved);
    // Abriu os Ajustes: o foco vai para o menu, na seção aberta.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !UiScale.of(context).isPhone) {
        _menuNodes[_section.index].requestFocus();
      }
    });
  }

  /// Entra no conteúdo da seção, sempre pelo primeiro item.
  void _enterContent() {
    final first = _contentNode.traversalDescendants.firstOrNull;
    first?.requestFocus();
  }

  void _toUpTarget() => widget.upTarget?.requestFocus();

  static final _backKeys = {
    LogicalKeyboardKey.escape,
    LogicalKeyboardKey.goBack,
    LogicalKeyboardKey.browserBack,
  };

  /// Menu: → entra no conteúdo; ↑ no primeiro item sobe para a engrenagem.
  KeyEventResult _onMenuKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
      _enterContent();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowUp &&
        FocusManager.instance.primaryFocus == _menuNodes.first &&
        widget.upTarget != null) {
      _toUpTarget();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _inContent(FocusNode? n) =>
      n != null && n.ancestors.contains(_contentNode);

  /// Chegando ao conteúdo de fora (↓ da barra de abas), o foco vai para o
  /// menu — não para um botão como Remover.
  void _onFocusMoved() {
    final now = FocusManager.instance.primaryFocus;
    final prev = _lastFocus;
    _lastFocus = now;
    if (!mounted || !_inContent(now) || _redirecting) return;
    if (prev == null || _inContent(prev) || _menuNodes.contains(prev)) return;
    // Só quando chegou com a seta (↓ da barra de abas); clique ou toque
    // ficam onde estão.
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    if (!keys.contains(LogicalKeyboardKey.arrowDown) &&
        !keys.contains(LogicalKeyboardKey.arrowUp)) {
      return;
    }
    // Voltando de um diálogo (Remover, Limpar…): fica no botão.
    final here = ModalRoute.of(context);
    final prevRoute = prev.context == null
        ? null
        : ModalRoute.of(prev.context!);
    if (prevRoute != null && prevRoute != here) return;
    _menuNodes[_section.index].requestFocus();
  }

  /// Setas no conteúdo: ← sai para a seção aberta no menu; ↓ não cai no
  /// menu (trocaria de seção); ↑ no topo sobe para a engrenagem; ← num campo
  /// de texto move o cursor. Voltar volta ao menu.
  KeyEventResult _onContentKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (e is KeyDownEvent && _backKeys.contains(e.logicalKey)) {
      _menuNodes[_section.index].requestFocus();
      return KeyEventResult.handled;
    }
    final dir = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => TraversalDirection.left,
      LogicalKeyboardKey.arrowUp => TraversalDirection.up,
      LogicalKeyboardKey.arrowDown => TraversalDirection.down,
      _ => null,
    };
    if (dir == null) return KeyEventResult.ignored;
    final before = FocusManager.instance.primaryFocus;
    final editing = before?.context
        ?.findAncestorStateOfType<EditableTextState>();
    if (dir == TraversalDirection.left && editing != null) {
      final sel = editing.textEditingValue.selection;
      if (!sel.isCollapsed || sel.baseOffset > 0) return KeyEventResult.ignored;
    }
    final keep = _section;
    _redirecting = true;
    final moved = before?.focusInDirection(dir) ?? false;
    // O foco muda num microtask: depois dele, corrige se caiu no menu.
    scheduleMicrotask(() {
      _redirecting = false;
      if (!mounted) return;
      final after = FocusManager.instance.primaryFocus;
      if (dir == TraversalDirection.up &&
          widget.upTarget != null &&
          (!moved || !_inContent(after))) {
        // Topo da seção: sobe para a engrenagem (não para uma aba qualquer).
        _toUpTarget();
        return;
      }
      if (!_menuNodes.contains(after)) return;
      if (dir == TraversalDirection.left) {
        if (after != _menuNodes[keep.index]) {
          _menuNodes[keep.index].requestFocus();
        }
      } else {
        before?.requestFocus();
      }
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final phone = UiScale.of(context).isPhone;
    final menu = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: phone ? null : _onMenuKey,
      child: FocusTraversalGroup(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final s in SettingsSection.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: FocusableTile(
                  focusNode: _menuNodes[s.index],
                  selected: !phone && s == _section,
                  // Conteúdo acompanha o foco (como os Ajustes da TV).
                  onFocused: phone
                      ? null
                      : () {
                          if (!_redirecting && _section != s) {
                            setState(() => _section = s);
                          }
                        },
                  // OK entra na seção (como →).
                  onSelect: () {
                    if (phone) return _openPage(s);
                    setState(() => _section = s);
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => _enterContent(),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(s.icon, size: 20, color: Brand.textSecondary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            s.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (phone)
                          const Icon(
                            Icons.chevron_right,
                            color: Brand.textDisabled,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (phone) return menu;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: 260, child: menu),
        Expanded(
          child: Focus(
            focusNode: _contentNode,
            onKeyEvent: _onContentKey,
            child: FocusTraversalGroup(
              child: ListView(
                key: ValueKey(_section),
                padding: const EdgeInsets.fromLTRB(16, 16, 32, 24),
                children: [
                  Text(
                    _section.label,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionBody(section: _section),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Conteúdo de cada seção.
class _SectionBody extends ConsumerWidget {
  const _SectionBody({required this.section});
  final SettingsSection section;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (section) {
    SettingsSection.lists => const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ListCard(kind: PlaylistKind.channels),
        SizedBox(height: 16),
        _ListCard(kind: PlaylistKind.vod),
        SizedBox(height: 16),
        _ListCard(kind: PlaylistKind.highlights),
        SizedBox(height: 16),
        _ListCard(kind: PlaylistKind.shows),
      ],
    ),
    SettingsSection.guide =>
      ref.watch(playlistProvider).value == null
          ? const Text(
              'Adicione uma lista de canais para usar o guia.',
              style: TextStyle(color: Brand.textSecondary),
            )
          : const EpgSettingsPanel(arrowShortcuts: false),
    SettingsSection.playback => const _PlaybackSection(),
    SettingsSection.profiles => const _ProfilesSection(),
    SettingsSection.parental => const ParentalCard(),
    SettingsSection.history => const _HistorySection(),
    SettingsSection.about => const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BrandLogo(size: 40),
        SizedBox(height: 8),
        Text('Versão $kAppVersion'),
        SizedBox(height: 16),
        Text(
          'Este produto usa a API do TMDB, mas não é endossado nem '
          'certificado pelo TMDB.',
          style: TextStyle(color: Brand.textDisabled, fontSize: 12),
        ),
      ],
    ),
  };
}

/// Latência, imagem, legendas e volume (valem na próxima abertura do player).
class _PlaybackSection extends ConsumerWidget {
  const _PlaybackSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(playbackPrefsProvider).value ?? PlaybackPrefs.defaults;
    void set(PlaybackPrefs Function(PlaybackPrefs) edit) =>
        ref.read(playbackPrefsProvider.notifier).change(edit);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Valem na próxima vez que o vídeo abrir.',
          style: TextStyle(color: Brand.textSecondary),
        ),
        _Choices(
          title: 'Ao vivo com baixa latência',
          hint: 'Menos atraso na transmissão; o Agressivo pode travar mais.',
          options: const {
            LiveLatency.off: 'Desligado',
            LiveLatency.balanced: 'Equilibrado',
            LiveLatency.aggressive: 'Agressivo',
          },
          value: p.latency,
          onPick: (v) => set((x) => x.copyWith(latency: v)),
        ),
        _Choices(
          title: 'Imagem',
          options: const {false: 'Original', true: 'Preencher a tela'},
          value: p.fill,
          onPick: (v) => set((x) => x.copyWith(fill: v)),
        ),
        _Choices(
          title: 'Legendas',
          label: 'Tamanho',
          options: const {
            SubSize.small: 'Pequena',
            SubSize.medium: 'Média',
            SubSize.large: 'Grande',
            SubSize.xlarge: 'Muito grande',
          },
          value: p.subSize,
          onPick: (v) => set((x) => x.copyWith(subSize: v)),
        ),
        _Choices(
          label: 'Cor',
          options: const {SubColor.white: 'Branca', SubColor.yellow: 'Amarela'},
          value: p.subColor,
          onPick: (v) => set((x) => x.copyWith(subColor: v)),
        ),
        _Choices(
          label: 'Fundo',
          options: const {
            SubBackground.none: 'Sem fundo',
            SubBackground.outline: 'Contorno',
            SubBackground.box: 'Faixa escura',
          },
          value: p.subBackground,
          onPick: (v) => set((x) => x.copyWith(subBackground: v)),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: const LinearGradient(
              colors: [Color(0xFF1D3557), Color(0xFF457B9D), Color(0xFF2A9D8F)],
            ),
          ),
          child: Text(
            'Assim fica a legenda.',
            textAlign: TextAlign.center,
            style: subtitleStyle(p),
          ),
        ),
        _Choices(
          title: 'Volume equilibrado',
          hint: 'Iguala o volume entre canais, comerciais e cenas.',
          options: const {false: 'Desligado', true: 'Ligado'},
          value: p.normalizeAudio,
          onPick: (v) => set((x) => x.copyWith(normalizeAudio: v)),
        ),
        _Choices(
          title: 'Pular abertura e resumo',
          hint: 'Filmes e séries com marcações no TheIntroDB.',
          options: const {
            SkipMode.ask: 'Mostrar botão',
            SkipMode.auto: 'Pular sozinho',
            SkipMode.off: 'Desligado',
          },
          value: p.skip,
          onPick: (v) => set((x) => x.copyWith(skip: v)),
        ),
        _Choices(
          title: 'Decodificação de vídeo',
          hint:
              'Hardware é bem mais leve. Se a imagem sair preta ou repetida, '
              'use Software.',
          options: const {
            VideoDecoder.hardware: 'Hardware (recomendado)',
            VideoDecoder.software: 'Software',
          },
          value: p.decoder,
          onPick: (v) => set((x) => x.copyWith(decoder: v)),
        ),
      ],
    );
  }
}

/// Uma linha de ajuste: título (opcional) e as opções em botões.
class _Choices<T> extends StatelessWidget {
  const _Choices({
    this.title,
    this.label,
    this.hint,
    required this.options,
    required this.value,
    required this.onPick,
  });
  final String? title;
  final String? label;
  final String? hint;
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onPick;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: title != null ? 20 : 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Text(
            title!,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        if (hint != null)
          Text(
            hint!,
            style: const TextStyle(color: Brand.textSecondary, fontSize: 12),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (label != null)
              SizedBox(
                width: 80,
                child: Text(
                  label!,
                  style: const TextStyle(color: Brand.textSecondary),
                ),
              ),
            Flexible(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final MapEntry(key: k, value: text) in options.entries)
                    FocusableTile(
                      selected: k == value,
                      onSelect: () => onPick(k),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: Text(text),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Versão mostrada em Sobre (igual ao pubspec.yaml).
const kAppVersion = '1.5.0';

String _two(int n) => n.toString().padLeft(2, '0');

/// Selo da lista: em dia (últimas 24 h) ou há quantos dias; arquivo: nada.
(String, Color)? _freshness(SavedPlaylist p, DateTime now) {
  if (p.isFile) return null;
  final age = now.difference(p.updatedAt);
  if (age < const Duration(hours: 24)) {
    return ('● em dia', const Color(0xFF46D369));
  }
  final days = age.inDays;
  return (
    '● atualizada há $days ${days == 1 ? 'dia' : 'dias'}',
    const Color(0xFFFFB703),
  );
}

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
  String get _title => switch (widget.kind) {
    PlaylistKind.channels => 'Canais',
    PlaylistKind.vod => 'Filmes e séries',
    PlaylistKind.highlights => 'Destaques',
    PlaylistKind.shows => 'Shows',
  };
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
    final path = await pickListFile(context);
    if (path == null || !mounted) return;
    await _run(() => _notifier.addFromFile(path, epgUrl: p.epgUrl));
  }

  Future<void> _confirmRemove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Remover a lista ${switch (widget.kind) {
            PlaylistKind.channels => 'de canais',
            PlaylistKind.vod => 'de filmes e séries',
            PlaylistKind.highlights => 'de destaques',
            PlaylistKind.shows => 'de shows',
          }}?',
        ),
        content: Text(switch (widget.kind) {
          PlaylistKind.channels =>
            'Os canais, o guia e o último canal saem deste aparelho.',
          PlaylistKind.vod => 'Os filmes e séries saem deste aparelho.',
          PlaylistKind.highlights =>
            'Os destaques voltam a ser sorteados da lista de filmes e séries.',
          PlaylistKind.shows => 'Os shows saem deste aparelho.',
        }),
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
              Icon(switch (widget.kind) {
                PlaylistKind.channels => Icons.live_tv,
                PlaylistKind.vod => Icons.movie_outlined,
                PlaylistKind.highlights => Icons.star_outline,
                PlaylistKind.shows => Icons.music_video,
              }, color: Brand.accent),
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
            Text('${p.channels.length} ${_isChannels ? 'canais' : 'itens'}'),
            if (_freshness(p, ref.watch(clockProvider)()) case (
              final label,
              final color,
            ))
              Text(label, style: TextStyle(color: color, fontSize: 13)),
            Text(
              'atualizada ${_two(p.updatedAt.toLocal().day)}/'
              '${_two(p.updatedAt.toLocal().month)} '
              '${_two(p.updatedAt.toLocal().hour)}:'
              '${_two(p.updatedAt.toLocal().minute)}',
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

/// Quantos itens há no Continuar e o botão de apagar o histórico.
class _HistorySection extends ConsumerWidget {
  const _HistorySection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n =
        (ref.watch(continueMoviesProvider).value?.length ?? 0) +
        (ref.watch(continueSeriesProvider).value?.length ?? 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$n no Continuar assistindo',
          style: const TextStyle(color: Brand.textSecondary),
        ),
        const SizedBox(height: 12),
        const _ClearHistory(),
      ],
    );
  }
}

/// Apaga onde parou em filmes e episódios (favoritos ficam).
class _ClearHistory extends ConsumerWidget {
  const _ClearHistory();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Align(
    alignment: Alignment.centerLeft,
    child: FilledButton.icon(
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

/// Perfis da casa e o botão de gerenciar (com senha, se houver).
class _ProfilesSection extends ConsumerWidget {
  const _ProfilesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(profilesProvider).value?.profiles ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final p in profiles)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                ProfileAvatar(avatar: p.avatar, size: 40),
                const SizedBox(width: 14),
                Text(p.name, style: const TextStyle(fontSize: 16)),
                if (p.kids) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Brand.accent.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'infantil',
                      style: TextStyle(color: Brand.accent, fontSize: 12),
                    ),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 8),
        FilledButton.icon(
          icon: const Icon(Icons.edit),
          label: const Text('Gerenciar perfis'),
          onPressed: () async {
            if (!await confirmParentalPin(
                  context,
                  ref,
                  title: 'Gerenciar perfis',
                ) ||
                !context.mounted) {
              return;
            }
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ProfilesManageScreen(),
              ),
            );
          },
        ),
      ],
    );
  }
}
