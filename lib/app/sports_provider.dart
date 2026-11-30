import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/channel.dart';
import '../core/sports/sport_event.dart';
import '../core/sports/sports_channels.dart';
import '../core/sports/sports_sources.dart';
import 'epg_provider.dart' show clockProvider;
import 'parental_providers.dart';

final _sportsHttpProvider = Provider<http.Client>((ref) => http.Client());

final scores365Provider = Provider<Scores365>(
  (ref) => Scores365(ref.watch(_sportsHttpProvider)),
);

final saimoScheduleProvider = Provider<SaimoSchedule>(
  (ref) => SaimoSchedule(ref.watch(_sportsHttpProvider)),
);

/// De onde veio a agenda.
enum SportsSource { scores365, saimo }

/// Agenda carregada.
class SportsData {
  const SportsData({
    required this.events,
    required this.source,
    required this.loadedAt,
    this.pendingChannels = 0,
    this.lastError,
  });

  /// Jogos com os canais já conhecidos (os outros entram quando chegam).
  final List<SportEvent> events;
  final SportsSource source;

  /// Quando a agenda inteira foi buscada (os placares atualizam à parte).
  final DateTime loadedAt;

  /// Jogos ainda buscando os canais (365Scores: um pedido por jogo).
  final int pendingChannels;

  /// Falha da última atualização (a agenda anterior continua na tela).
  final String? lastError;

  SportsData copyWith({
    List<SportEvent>? events,
    int? pendingChannels,
    String? lastError,
    bool clearError = false,
  }) => SportsData(
    events: events ?? this.events,
    source: source,
    loadedAt: loadedAt,
    pendingChannels: pendingChannels ?? this.pendingChannels,
    lastError: clearError ? null : lastError ?? this.lastError,
  );
}

/// Agenda inteira de novo depois disto; antes, só os placares.
const sportsFullReload = Duration(minutes: 30);

/// Atualização com a aba aberta (como no SaimoTV).
const sportsTick = Duration(minutes: 3);

/// Pedidos de canais ao mesmo tempo.
const _parallel = 6;

final sportsProvider = AsyncNotifierProvider<SportsNotifier, SportsData>(
  SportsNotifier.new,
  // Sem repetir sozinho: a tela mostra o erro com "Tentar de novo".
  retry: (_, _) => null,
);

/// Agenda de jogos: 365Scores; se ele falhar, a do SaimoTV.
class SportsNotifier extends AsyncNotifier<SportsData> {
  /// Canais de cada jogo do 365Scores (não mudam; buscados uma vez).
  final _channels = <String, List<String>>{};
  int _generation = 0;
  bool _ticking = false;

  DateTime get _now => ref.read(clockProvider)();

  @override
  Future<SportsData> build() => _loadFull();

  Future<SportsData> _loadFull() async {
    final gen = ++_generation;
    final now = _now;
    final today = DateTime(now.year, now.month, now.day);
    try {
      final api = ref.read(scores365Provider);
      // Hoje e amanhã numa consulta; depois de amanhã em outra (o servidor
      // não devolve intervalos maiores).
      final parts = await Future.wait([
        api.schedule(today, today.add(const Duration(days: 1))),
        api.schedule(
          today.add(const Duration(days: 2)),
          today.add(const Duration(days: 2)),
        ),
      ]);
      final all = {
        for (final e in parts.expand((p) => p))
          if (e.status != SportStatus.ended) e.id: e,
      }.values.toList()..sort((a, b) => a.start.compareTo(b.start));
      final known = [
        for (final e in all)
          if (_channels[e.id] case final names?)
            e.copyWith(channelNames: names),
      ];
      final missing = [
        for (final e in all)
          if (!_channels.containsKey(e.id)) e,
      ];
      if (missing.isNotEmpty) {
        unawaited(_fetchChannels(missing, gen));
      }
      return SportsData(
        events: known,
        source: SportsSource.scores365,
        loadedAt: now,
        pendingChannels: missing.length,
      );
    } on SportsLoadException {
      final events = await ref.read(saimoScheduleProvider).load();
      return SportsData(
        events: events,
        source: SportsSource.saimo,
        loadedAt: now,
      );
    }
  }

  /// Busca os canais dos jogos aos poucos (os mais próximos primeiro) e vai
  /// mostrando cada jogo assim que o canal chega.
  Future<void> _fetchChannels(List<SportEvent> events, int gen) async {
    final api = ref.read(scores365Provider);
    final queue = [...events];
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final e = queue.removeAt(0);
        List<String> names;
        try {
          names = await api.channels(e.id);
        } on SportsLoadException {
          names = const [];
        }
        if (!ref.mounted || gen != _generation) return;
        _channels[e.id] = names;
        final cur = state.value;
        if (cur == null) continue;
        state = AsyncData(
          cur.copyWith(
            events: names.isEmpty
                ? cur.events
                : ([...cur.events, e.copyWith(channelNames: names)]
                    ..sort((a, b) => a.start.compareTo(b.start))),
            pendingChannels: cur.pendingChannels > 0
                ? cur.pendingChannels - 1
                : 0,
          ),
        );
      }
    }

    await Future.wait([for (var i = 0; i < _parallel; i++) worker()]);
  }

  /// Chamado a cada [sportsTick] com a aba aberta: placares dos jogos em
  /// andamento; a agenda inteira de novo a cada [sportsFullReload].
  Future<void> tick() async {
    final cur = state.value;
    if (cur == null || _ticking) return;
    _ticking = true;
    try {
      if (cur.source == SportsSource.saimo ||
          _now.difference(cur.loadedAt) >= sportsFullReload) {
        final fresh = await _loadFull();
        if (ref.mounted) state = AsyncData(fresh);
        return;
      }
      await _refreshScores(cur);
    } on SportsLoadException catch (e) {
      if (ref.mounted) {
        state = AsyncData(state.value!.copyWith(lastError: e.message));
      }
    } finally {
      _ticking = false;
    }
  }

  /// Placar dos jogos que já começaram ou começam logo.
  Future<void> _refreshScores(SportsData cur) async {
    final soon = _now.add(const Duration(minutes: 10));
    final ids = [
      for (final e in cur.events)
        if (e.status != SportStatus.ended && !e.start.isAfter(soon)) e.id,
    ];
    if (ids.isEmpty) return;
    final fresh = {
      for (final e in await ref.read(scores365Provider).games(ids)) e.id: e,
    };
    if (!ref.mounted) return;
    final now = state.value ?? cur;
    state = AsyncData(
      now.copyWith(
        clearError: true,
        events: [
          for (final e in now.events)
            if (fresh[e.id] case final f?)
              e.copyWith(
                status: f.status,
                homeScore: f.homeScore,
                awayScore: f.awayScore,
                clock: f.clock,
              )
            else
              e,
        ],
      ),
    );
  }

  /// "Tentar de novo": busca tudo outra vez.
  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_loadFull);
  }
}

/// Um jogo com os canais da lista onde ele passa.
class SportGame {
  const SportGame(this.event, this.channels);
  final SportEvent event;
  final List<Channel> channels;
}

/// Jogos que passam em algum canal da lista, com esses canais.
final sportGamesProvider = Provider<AsyncValue<List<SportGame>>>((ref) {
  final data = ref.watch(sportsProvider);
  final channels = ref.watch(channelsProvider);
  if (channels is AsyncLoading || data is AsyncLoading) {
    return const AsyncLoading();
  }
  if (data case AsyncError(:final error, :final stackTrace)) {
    return AsyncError(error, stackTrace);
  }
  final matcher = SportsChannelMatcher(channels.value ?? const []);
  return AsyncData([
    for (final e in data.value!.events)
      if (matcher.matchAll(e.channelNames) case final chs when chs.isNotEmpty)
        SportGame(e, chs),
  ]);
});
