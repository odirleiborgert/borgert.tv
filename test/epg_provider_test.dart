import 'dart:convert';

import 'package:bbox/app/epg_provider.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/core/epg/epg_guide.dart';
import 'package:bbox/core/epg/epg_loader.dart';
import 'package:bbox/core/epg/programme.dart';
import 'package:bbox/core/storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

final now = DateTime.utc(2026, 11, 26, 20, 30);
const xml = '''<tv><channel id="E1.br"><display-name>Esporte 1</display-name></channel>
<programme start="20261126200000 +0000" stop="20261126210000 +0000" channel="E1.br"><title>Novo</title></programme></tv>''';

class Env {
  Env({String? epgUrl = 'http://g/e.xml', EpgGuide? cached, int status = 200}) {
    storage = MemoryStorage()
      ..playlist = SavedPlaylist(source: 's', channels: sampleChannels, updatedAt: DateTime(2026), epgUrl: epgUrl)
      ..epg = cached;
    container = ProviderContainer(overrides: [
      storageProvider.overrideWith((ref) async => storage),
      clockProvider.overrideWithValue(() => now),
      epgLoaderProvider.overrideWithValue(EpgLoader(MockClient((_) async {
        requests++;
        return http.Response.bytes(utf8.encode(status == 200 ? xml : 'erro'), status);
      }))),
    ]);
  }
  late final MemoryStorage storage;
  late final ProviderContainer container;
  int requests = 0;

  Future<EpgGuide?> settle() async {
    await container.read(epgProvider.future);
    await container.read(epgProvider.notifier).idle;
    return container.read(epgProvider).value;
  }
}

EpgGuide cachedGuide(DateTime fetchedAt) => EpgGuide(
      sourceUrl: 'http://g/e.xml',
      fetchedAt: fetchedAt,
      byChannel: {
        'http://e1': [Programme(start: DateTime.utc(2026, 11, 26, 20), stop: DateTime.utc(2026, 11, 26, 21), title: 'Antigo')],
      },
    );

void main() {
  test('sem cache: baixa e salva', () async {
    final e = Env();
    addTearDown(e.container.dispose);
    final g = await e.settle();
    expect(e.requests, 1);
    expect(g!.nowFor('http://e1', now)!.title, 'Novo');
    expect(e.storage.epg!.nowFor('http://e1', now)!.title, 'Novo');
  });

  test('cache fresco: não baixa', () async {
    final e = Env(cached: cachedGuide(now.subtract(const Duration(hours: 1))));
    addTearDown(e.container.dispose);
    final g = await e.settle();
    expect(e.requests, 0);
    expect(g!.nowFor('http://e1', now)!.title, 'Antigo');
  });

  test('cache com 13 h: baixa', () async {
    final e = Env(cached: cachedGuide(now.subtract(const Duration(hours: 13))));
    addTearDown(e.container.dispose);
    final g = await e.settle();
    expect(e.requests, 1);
    expect(g!.nowFor('http://e1', now)!.title, 'Novo');
  });

  test('erro mantém o guia anterior e registra a mensagem', () async {
    final e = Env(cached: cachedGuide(now.subtract(const Duration(hours: 13))), status: 500);
    addTearDown(e.container.dispose);
    final g = await e.settle();
    expect(g!.nowFor('http://e1', now)!.title, 'Antigo');
    expect(e.container.read(epgProvider.notifier).lastError, 'Não consegui baixar o guia');
  });

  test('lista sem guia: nada', () async {
    final e = Env(epgUrl: null);
    addTearDown(e.container.dispose);
    expect(await e.settle(), isNull);
    expect(e.requests, 0);
  });
}
