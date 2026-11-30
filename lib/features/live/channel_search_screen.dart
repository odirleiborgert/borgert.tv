import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/parental_providers.dart';
import '../../core/channel_prefs.dart';
import '../../widgets/back_on_esc.dart';
import '../../widgets/focusable_tile.dart';
import '../player/player_screen.dart';
import 'channel_logo.dart';

/// Busca de canais por nome ou número (lupa ou Ctrl+F no Ao vivo).
class ChannelSearchScreen extends ConsumerStatefulWidget {
  const ChannelSearchScreen({super.key});

  @override
  ConsumerState<ChannelSearchScreen> createState() =>
      _ChannelSearchScreenState();
}

class _ChannelSearchScreenState extends ConsumerState<ChannelSearchScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(channelsProvider).value ?? const [];
    final results = searchChannels(all, _query);
    return BackOnEsc(
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Row(
                  children: [
                    // Focável: ↑ no campo de busca chega aqui pelo controle.
                    IconButton(
                      tooltip: 'Voltar',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back),
                      style: ButtonStyle(
                        side: WidgetStateProperty.resolveWith(
                          (states) => states.contains(WidgetState.focused)
                              ? const BorderSide(color: Brand.accent, width: 2)
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Shortcuts(
                        shortcuts: const {
                          SingleActivator(LogicalKeyboardKey.arrowDown):
                              NextFocusIntent(),
                          SingleActivator(LogicalKeyboardKey.arrowUp):
                              PreviousFocusIntent(),
                        },
                        child: TextField(
                          controller: _search,
                          autofocus: true,
                          onChanged: (v) => setState(() => _query = v),
                          style: const TextStyle(fontSize: 18),
                          decoration: const InputDecoration(
                            hintText: 'Buscar canais',
                            prefixIcon: Icon(Icons.search),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _query.trim().isEmpty
                    ? const SizedBox()
                    : results.isEmpty
                    ? const Center(
                        child: Text('Nenhum canal com esse nome ou número.'),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: results.length,
                        itemBuilder: (context, i) {
                          final c = results[i];
                          return FocusableTile(
                            onSelect: () => ref.read(playChannelsProvider)(
                              context,
                              results,
                              i,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 48,
                                    child: Text(
                                      '${c.number}',
                                      style: const TextStyle(
                                        color: Brand.textSecondary,
                                      ),
                                    ),
                                  ),
                                  ChannelLogo(channel: c),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Text(
                                      c.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
