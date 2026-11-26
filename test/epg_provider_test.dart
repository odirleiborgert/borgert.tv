import 'dart:async';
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
const xml =
    '''<tv><channel id="E1.br"><display-name>Esporte 1</display-name></channel>
<programme start="20261126200000 +0000" stop="20261126210000 +0000" channel="E1.br"><title>Novo</title></programme></tv>''';

class Env {
  Env({
    String? epgUrl = 'http://g/e.xml',
    EpgGuide? cached,
    int status = 200,
    this.gate,
  }) {
    storage = MemoryStorage()
      ..playlist = SavedPlaylist(
        source: 's',
        channels: sampleChannels,
        updatedAt: DateTime(2026),
        epgUrl: epgUrl,
      )
      ..epg = cached;
    container = ProviderContainer(
      overrides: [
        storageProvider.overrideWith((ref) async => storage),
        clockProvider.overrideWithValue(() => clock),
        epgLoaderProvider.overrideWithValue(
          EpgLoader(
            MockClient((req) async {
              requests++;
              urls.add(req.url.toString());
              if (gate != null && req.url.toString() == 'http://g/e.xml') {
                await gate!.future;
              }
              return http.Response.bytes(
                utf8.encode(status == 200 ? xml : 'erro'),
                status,
              );
            }),
          ),
        ),
      ],
    );
  }
  late final MemoryStorage storage;
  late final ProviderContainer container;
  int requests = 0;
  final urls = <String>[];
  DateTime clock = now;
  final Completer<void>? gate;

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
    'http://e1': [
      Programme(
        start: DateTime.utc(2026, 11, 26, 20),
        stop: DateTime.utc(2026, 11, 26, 21),
        title: 'Antigo',
      ),
    ],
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
    final e = Env(
      cached: cachedGuide(now.subtract(const Duration(hours: 13))),
      status: 500,
    );
    addTearDown(e.container.dispose);
    final g = await e.settle();
    expect(g!.nowFor('http://e1', now)!.title, 'Antigo');
    expect(
      e.container.read(epgProvider.notifier).lastError,
      'Não consegui baixar o guia',
    );
  });

  test('lista sem guia: nada', () async {
    final e = Env(epgUrl: null);
    addTearDown(e.container.dispose);
    expect(await e.settle(), isNull);
    expect(e.requests, 0);
  });

  test('app aberto: guia vencido é atualizado ao checar', () async {
    final e = Env();
    addTearDown(e.container.dispose);
    await e.settle();
    expect(e.requests, 1);
    e.clock = now.add(const Duration(hours: 13));
    e.container.read(epgProvider.notifier).checkStale();
    await e.container.read(epgProvider.notifier).idle;
    expect(e.requests, 2);
    e.container.read(epgProvider.notifier).checkStale();
    await e.container.read(epgProvider.notifier).idle;
    expect(e.requests, 2, reason: 'guia recém-baixado não baixa de novo');
  });

  test(
    'troca de endereço durante o download baixa o novo e descarta o antigo',
    () async {
      final gate = Completer<void>();
      final e = Env(gate: gate);
      addTearDown(e.container.dispose);
      await e.container.read(epgProvider.future);
      await Future<void>.delayed(
        const Duration(milliseconds: 50),
      ); // download A em andamento
      await e.container
          .read(playlistProvider.notifier)
          .setEpgUrl('http://g/novo.xml');
      gate.complete();
      await e.settle();
      await e.container.read(epgProvider.notifier).idle;
      expect(e.urls, contains('http://g/novo.xml'));
      expect(
        e.container.read(epgProvider).value?.sourceUrl,
        'http://g/novo.xml',
      );
      expect(e.storage.epg?.sourceUrl, 'http://g/novo.xml');
    },
  );

  test(
    'lista de canais atualizada depois do guia: baixa o guia de novo',
    () async {
      final e = Env(
        cached: cachedGuide(now.subtract(const Duration(hours: 1))),
      );
      addTearDown(e.container.dispose);
      e.storage.playlist = SavedPlaylist(
        source: 's',
        channels: sampleChannels,
        updatedAt: now,
        epgUrl: 'http://g/e.xml',
      );
      await e.settle();
      expect(e.requests, 1);
    },
  );
}
