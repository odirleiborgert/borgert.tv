import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../app/channel_providers.dart';
import '../../app/hero_provider.dart';
import '../../app/shell_providers.dart';
import '../../app/ui_scale.dart';
import '../../app/vod_providers.dart';
import '../../app/watch_providers.dart';
import '../../core/channel.dart';
import '../../widgets/focus_first.dart';
import '../../widgets/focusable_tile.dart';
import '../live/channel_logo.dart';
import '../player/player_screen.dart';
import '../vod/hero_banner.dart';
import '../vod/hero_carousel.dart';
import '../vod/vod_browse_screen.dart';
import '../vod/vod_rows.dart';

/// Aba Início: destaques que se alternam (filmes e séries) e, embaixo,
/// Continuar assistindo, Ao vivo (5 canais sorteados), Favoritos e Canais favoritos.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(vodCatalogProvider);
    final live = _channelRow(
      context,
      ref,
      'Ao vivo',
      ref.watch(liveSampleProvider).value ?? const [],
    );
    final channels = _channelRow(
      context,
      ref,
      'Canais favoritos',
      ref.watch(favoriteChannelsProvider).value ?? const [],
    );
    if (catalog case AsyncData(value: null)) {
      // Sem filmes e séries: o que houver de canais + convite para a lista.
      return ListView(
        padding: EdgeInsets.only(
          top: kTopBarHeight * UiScale.of(context).factor,
          bottom: 24,
        ),
        children: [
          ?live,
          ?channels,
          SizedBox(height: UiScale.of(context)(48)),
          const NoVodList(),
        ],
      );
    }
    if (catalog is AsyncError) {
      return const Center(
        child: Text('Não consegui ler a lista de filmes e séries'),
      );
    }
    // Catálogo ainda montando: mostra já os canais; destaques e filmes
    // entram quando ele ficar pronto.
    final loadingVod = catalog.value == null;

    final heroAsync = ref.watch(homeHeroProvider);
    final picks = heroAsync.value ?? const [];
    final cont = ref.watch(continueAllProvider).value ?? const [];
    final favs = ref.watch(favoriteVodProvider).value ?? const [];
    final hasHero = picks.isNotEmpty || heroAsync.isLoading;
    final rows = [
      if (cont.isNotEmpty)
        PosterRow(
          title: 'Continuar assistindo',
          wide: true,
          children: [for (final i in cont) continueCard(context, ref, i)],
        ),
      ?live,
      if (favs.isNotEmpty)
        PosterRow(
          title: 'Favoritos',
          wide: true,
          children: [for (final f in favs) favoriteCard(context, f)],
        ),
      ?channels,
    ];
    return NotificationListener<ScrollUpdateNotification>(
      // Barra de abas ganha fundo quando o conteúdo rola.
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical) {
          ref.read(topBarSolidProvider.notifier).set(n.metrics.pixels > 40);
        }
        return false;
      },
      child: ListView(
        padding: EdgeInsets.only(
          top: hasHero ? 0 : kTopBarHeight * UiScale.of(context).factor,
          bottom: 24,
        ),
        children: [
          if (picks.isNotEmpty)
            HeroCarousel(picks: picks)
          else if (heroAsync.isLoading)
            SizedBox(
              height: heroHeight(context), // espaço do destaque
              child: loadingVod ? const _LoadingVod() : null,
            ),
          // Sem destaque: foco inicial na primeira fileira.
          if (picks.isEmpty && rows.isNotEmpty)
            FocusFirst(
              delay: hasHero ? const Duration(milliseconds: 1500) : null,
              child: rows.first,
            ),
          ...picks.isEmpty ? rows.skip(1) : rows,
        ],
      ),
    );
  }

  /// Fileira de canais; o zapping no player anda só pelos canais dela.
  Widget? _channelRow(
    BuildContext context,
    WidgetRef ref,
    String title,
    List<Channel> list,
  ) {
    if (list.isEmpty) return null;
    final scale = UiScale.of(context);
    return PosterRow(
      title: title,
      height: scale(_ChannelCard.boxHeight + 52) + 24,
      children: [
        for (var i = 0; i < list.length; i++)
          _ChannelCard(
            key: ValueKey('$title:${list[i].url}'),
            channel: list[i],
            onSelect: () => ref.read(playChannelsProvider)(context, list, i),
          ),
      ],
    );
  }
}

/// No lugar do destaque enquanto a lista de filmes e séries carrega.
class _LoadingVod extends StatelessWidget {
  const _LoadingVod();

  @override
  Widget build(BuildContext context) {
    final scale = UiScale.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: scale(16)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox.square(
            dimension: scale(18),
            child: const CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: scale(12)),
          Flexible(
            child: Text(
              'Carregando filmes e séries…',
              style: TextStyle(fontSize: scale(16), color: Colors.white70),
            ),
          ),
        ],
      ),
    );
  }
}

/// Canal favorito: logo num cartão largo e o nome embaixo.
class _ChannelCard extends StatelessWidget {
  const _ChannelCard({
    super.key,
    required this.channel,
    required this.onSelect,
  });
  final Channel channel;
  final VoidCallback onSelect;

  static const boxWidth = 200.0;
  static const boxHeight = 112.0;

  @override
  Widget build(BuildContext context) {
    final scale = UiScale.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: scale(6), vertical: 12),
      child: SizedBox(
        width: scale(boxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FocusableTile(
              onSelect: onSelect,
              focusScale: 1.06,
              showBackground: false,
              radius: BorderRadius.circular(Brand.radius),
              child: Container(
                width: scale(boxWidth),
                height: scale(boxHeight),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Brand.surface,
                  borderRadius: BorderRadius.circular(Brand.radius),
                ),
                child: ChannelLogo(channel: channel, size: scale(64)),
              ),
            ),
            SizedBox(height: scale(8)),
            GestureDetector(
              onTap: onSelect,
              child: Text(
                channel.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: scale(14),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
