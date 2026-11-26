import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/epg/epg_guide.dart';
import '../core/epg/epg_loader.dart';
import 'providers.dart';

/// Relógio injetável (testes usam horário fixo).
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final epgLoaderProvider = Provider<EpgLoader>((ref) => EpgLoader(http.Client()));

final epgProvider = AsyncNotifierProvider<EpgNotifier, EpgGuide?>(EpgNotifier.new);

class EpgNotifier extends AsyncNotifier<EpgGuide?> {
  /// Mensagem do último erro de atualização (o guia anterior continua valendo).
  String? lastError;
  bool get refreshing => _pending != null;
  Future<void>? _pending;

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
    if (usable == null || usable.isStale(url, ref.read(clockProvider)())) {
      // Atualiza em segundo plano: a tela usa o cache enquanto isso.
      _pending ??= Future(() {}).then((_) => _refresh(url));
    }
    return usable;
  }

  /// Baixa o guia de novo agora.
  Future<void> refresh() async {
    final url = (await ref.read(playlistProvider.future))?.epgUrl;
    if (url == null) return;
    await idle;
    _pending = _refresh(url);
    await _pending;
  }

  Future<void> _refresh(String url) async {
    try {
      final playlist = await ref.read(playlistProvider.future);
      if (playlist == null || !ref.mounted) return;
      final loader = ref.read(epgLoaderProvider);
      final storage = await ref.read(storageProvider.future);
      final guide = await loader.load(url, playlist.channels, ref.read(clockProvider)());
      await storage.saveEpg(guide);
      if (!ref.mounted) return;
      lastError = null;
      state = AsyncData(guide);
    } on EpgLoadException catch (e) {
      if (!ref.mounted) return;
      lastError = e.message;
      ref.notifyListeners();
    } finally {
      _pending = null;
    }
  }
}
