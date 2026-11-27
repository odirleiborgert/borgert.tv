import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../core/epg/epg_guide.dart';
import '../core/epg/epg_loader.dart';
import 'providers.dart';

/// Relógio injetável (testes usam horário fixo).
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final epgLoaderProvider = Provider<EpgLoader>(
  (ref) => EpgLoader(http.Client(), tempDir: getTemporaryDirectory),
);

final epgProvider = AsyncNotifierProvider<EpgNotifier, EpgGuide?>(
  EpgNotifier.new,
);

class EpgNotifier extends AsyncNotifier<EpgGuide?> {
  /// Mensagem do último erro de atualização (o guia anterior continua valendo).
  String? lastError;
  bool get refreshing => _pending != null;

  Future<void>? _pending;
  String? _pendingUrl;

  /// Completa quando não há atualização em andamento.
  Future<void> get idle async {
    while (_pending != null) {
      await _pending;
    }
  }

  @override
  Future<EpgGuide?> build() async {
    final playlist = await ref.watch(playlistProvider.future);
    final url = playlist?.epgUrl;
    if (url == null) return null;
    final storage = await ref.read(storageProvider.future);
    final cached = await storage.loadEpg();
    final usable = cached?.sourceUrl == url ? cached : null;
    // Lista de canais atualizada/trocada depois do guia: os links dos canais
    // podem ter mudado, e o guia é ligado pelos links.
    final listNewer =
        usable != null && playlist!.updatedAt.isAfter(usable.fetchedAt);
    if (usable == null ||
        listNewer ||
        usable.isStale(url, ref.read(clockProvider)())) {
      // Atualiza em segundo plano: a tela usa o cache enquanto isso.
      _schedule(url);
    }
    return usable;
  }

  /// Chamado periodicamente: baixa de novo se o guia venceu (12 h).
  void checkStale() {
    final url = ref.read(playlistProvider).value?.epgUrl;
    if (url == null) return;
    final g = state.value;
    if (g == null || g.isStale(url, ref.read(clockProvider)())) _schedule(url);
  }

  /// Baixa o guia de novo agora.
  Future<void> refresh() async {
    final url = (await ref.read(playlistProvider.future))?.epgUrl;
    if (url == null) return;
    if (_pendingUrl != url) {
      _schedule(url);
    } else {
      // Já baixando este endereço: espera e baixa de novo (pedido explícito).
      await idle;
      _schedule(url);
    }
    await idle;
  }

  /// Agenda um download, em fila após o que estiver em andamento.
  /// O mesmo endereço já na fila não é baixado duas vezes.
  void _schedule(String url) {
    if (_pendingUrl == url) return;
    final previous = _pending;
    _pendingUrl = url;
    late final Future<void> job;
    job =
        Future(() async {
          if (previous != null) await previous;
          await _refresh(url);
        }).whenComplete(() {
          if (identical(_pending, job)) {
            _pending = null;
            _pendingUrl = null;
          }
        });
    _pending = job;
  }

  Future<void> _refresh(String url) async {
    try {
      final playlist = await ref.read(playlistProvider.future);
      if (playlist == null || playlist.epgUrl != url || !ref.mounted) return;
      final loader = ref.read(epgLoaderProvider);
      final storage = await ref.read(storageProvider.future);
      final guide = await loader.load(
        url,
        playlist.channels,
        ref.read(clockProvider)(),
      );
      // O endereço pode ter mudado durante o download: descarta o antigo.
      if (!ref.mounted) return;
      final current = (await ref.read(playlistProvider.future))?.epgUrl;
      if (current != url || !ref.mounted) return;
      await storage.saveEpg(guide);
      if (!ref.mounted) return;
      lastError = null;
      state = AsyncData(guide);
    } on EpgLoadException catch (e) {
      if (!ref.mounted) return;
      lastError = e.message;
      ref.notifyListeners();
    }
  }
}
