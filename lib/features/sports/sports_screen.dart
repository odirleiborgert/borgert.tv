import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/epg_provider.dart' show clockProvider;
import '../../app/sports_provider.dart';
import '../../core/channel.dart';
import '../../core/sports/sport_event.dart';
import '../../widgets/focus_first.dart';
import '../../widgets/focusable_tile.dart';
import '../live/channel_logo.dart';
import '../player/player_screen.dart';

/// Aba Esportes: jogos de hoje e dos próximos dias que passam nos canais da
/// lista, com o placar ao vivo. OK abre o canal do jogo.
class SportsScreen extends ConsumerStatefulWidget {
  const SportsScreen({super.key});

  @override
  ConsumerState<SportsScreen> createState() => _SportsScreenState();
}

class _SportsScreenState extends ConsumerState<SportsScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Aba aberta: placar e agenda em dia (e jogos mudam de grupo com a hora).
    _tick = Timer.periodic(sportsTick, (_) {
      if (!mounted) return;
      ref.read(sportsProvider.notifier).tick();
      setState(() {});
    });
    // Voltando à aba depois de um tempo: atualiza já.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final cur = ref.read(sportsProvider).value;
      if (cur != null) ref.read(sportsProvider.notifier).tick();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _open(SportGame game) async {
    final channels = game.channels;
    var index = 0;
    if (channels.length > 1) {
      final picked = await showDialog<int>(
        context: context,
        builder: (_) => _ChannelPicker(game: game),
      );
      if (picked == null || !mounted) return;
      index = picked;
    }
    // No player, ↑↓ troca entre os canais deste jogo.
    await ref.read(playChannelsProvider)(context, channels, index);
  }

  @override
  Widget build(BuildContext context) {
    final games = ref.watch(sportGamesProvider);
    final data = ref.watch(sportsProvider).value;
    final now = ref.read(clockProvider)();
    return Scaffold(
      body: SafeArea(
        child: switch (games) {
          AsyncData(:final value) => _agenda(value, data, now),
          AsyncError() => _Message(
            icon: Icons.cloud_off,
            title: 'Não foi possível carregar a agenda',
            detail: '${games.error}',
            action: 'Tentar de novo',
            onAction: () => ref.read(sportsProvider.notifier).retry(),
          ),
          _ => const _Message(
            icon: Icons.sports_soccer,
            title: 'Montando a agenda…',
            loading: true,
          ),
        },
      ),
    );
  }

  Widget _agenda(List<SportGame> games, SportsData? data, DateTime now) {
    final sections = groupSportEvents(games, (g) => g.event, now);
    final pending = data?.pendingChannels ?? 0;
    if (sections.isEmpty) {
      return pending > 0
          ? const _Message(
              icon: Icons.sports_soccer,
              title: 'Procurando os canais dos jogos…',
              loading: true,
            )
          : const _Message(
              icon: Icons.sports_soccer,
              title: 'Nenhum jogo nos canais da sua lista',
              detail: 'A agenda mostra hoje e os próximos dois dias.',
            );
    }
    return FocusFirst(
      child: FocusTraversalGroup(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          children: [
            if (pending > 0 || data?.lastError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  pending > 0
                      ? 'Procurando os canais de mais $pending jogos…'
                      : 'Placar sem atualizar: ${data!.lastError}',
                  style: const TextStyle(
                    color: Brand.textDisabled,
                    fontSize: 13,
                  ),
                ),
              ),
            for (final (section, list) in sections) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                child: Row(
                  children: [
                    if (section == SportSection.live) ...[
                      const _LiveDot(),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      section.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${list.length}',
                      style: const TextStyle(color: Brand.textDisabled),
                    ),
                  ],
                ),
              ),
              for (final g in list)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: FocusableTile(
                    focusScale: 1.01,
                    onSelect: () => _open(g),
                    child: _GameRow(
                      game: g,
                      showDate: section == SportSection.later,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

const _weekdays = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
String _two(int v) => v.toString().padLeft(2, '0');

/// Uma linha da agenda: horário (ou AO VIVO), campeonato, times com placar
/// e os canais da lista.
class _GameRow extends StatelessWidget {
  const _GameRow({required this.game, required this.showDate});
  final SportGame game;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final e = game.event;
    final live = e.status == SportStatus.live;
    final start = e.start.toLocal();
    final time = '${_two(start.hour)}:${_two(start.minute)}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 84,
            child: live
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _LiveBadge(),
                      if (e.clock case final c?) ...[
                        const SizedBox(height: 4),
                        Text(
                          c,
                          style: const TextStyle(
                            color: Brand.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        time,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (showDate)
                        Text(
                          '${_weekdays[start.weekday - 1]} '
                          '${_two(start.day)}/${_two(start.month)}',
                          style: const TextStyle(
                            color: Brand.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (e.leagueLogo case final l?) ...[
                      _Crest(url: l, size: 16),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        [?e.sport, e.league].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Brand.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    _Crest(url: e.home.logo, size: 24),
                    const SizedBox(width: 8),
                    Flexible(child: _TeamName(e.home.name)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        e.hasScore ? '${e.homeScore}  x  ${e.awayScore}' : 'x',
                        style: TextStyle(
                          fontSize: e.hasScore ? 18 : 15,
                          fontWeight: FontWeight.w800,
                          color: e.hasScore
                              ? Brand.textPrimary
                              : Brand.textDisabled,
                        ),
                      ),
                    ),
                    Flexible(child: _TeamName(e.away.name)),
                    const SizedBox(width: 8),
                    _Crest(url: e.away.logo, size: 24),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          SizedBox(
            width: 220,
            child: Text(
              game.channels.map((c) => c.name).join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: const TextStyle(color: Brand.textSecondary, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}

class _TeamName extends StatelessWidget {
  const _TeamName(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => Text(
    name,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
  );
}

/// Escudo do time ou do campeonato; sem imagem, um espaço do mesmo tamanho.
class _Crest extends StatelessWidget {
  const _Crest({required this.url, required this.size});
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final u = url;
    final empty = SizedBox(width: size, height: size);
    if (u == null) return empty;
    return Image.network(
      u,
      width: size,
      height: size,
      fit: BoxFit.contain,
      cacheWidth: (size * 2).round(),
      errorBuilder: (_, _, _) => empty,
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: const Color(0xFFE53935),
      borderRadius: BorderRadius.circular(4),
    ),
    child: const Text(
      'AO VIVO',
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
    ),
  );
}

class _LiveDot extends StatelessWidget {
  const _LiveDot();

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: const BoxDecoration(
      color: Color(0xFFE53935),
      shape: BoxShape.circle,
    ),
  );
}

/// Jogo em mais de um canal: escolhe onde assistir.
class _ChannelPicker extends StatelessWidget {
  const _ChannelPicker({required this.game});
  final SportGame game;

  @override
  Widget build(BuildContext context) {
    final e = game.event;
    return Dialog(
      backgroundColor: Brand.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 420),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${e.home.name} x ${e.away.name}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Onde assistir',
                style: TextStyle(color: Brand.textSecondary),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (var i = 0; i < game.channels.length; i++)
                      FocusableTile(
                        autofocus: i == 0,
                        focusScale: 1.02,
                        onSelect: () => Navigator.of(context).pop(i),
                        child: _PickRow(channel: game.channels[i]),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({required this.channel});
  final Channel channel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    child: Row(
      children: [
        Text(
          '${channel.number}',
          style: const TextStyle(color: Brand.textSecondary),
        ),
        const SizedBox(width: 12),
        ChannelLogo(channel: channel, size: 32),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            channel.name,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

/// Aviso no meio da tela (carregando, vazio ou erro com "Tentar de novo").
class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    this.detail,
    this.action,
    this.onAction,
    this.loading = false,
  });
  final IconData icon;
  final String title;
  final String? detail;
  final String? action;
  final VoidCallback? onAction;
  final bool loading;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            const SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(strokeWidth: 3),
            )
          else
            Icon(icon, size: 48, color: Brand.textDisabled),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(fontSize: 17)),
          if (detail case final d?) ...[
            const SizedBox(height: 6),
            Text(
              d,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Brand.textSecondary),
            ),
          ],
          if (action case final a?) ...[
            const SizedBox(height: 16),
            FilledButton(autofocus: true, onPressed: onAction, child: Text(a)),
          ],
        ],
      ),
    ),
  );
}
