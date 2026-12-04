import 'dart:io';

import 'package:bbox/app/playback_providers.dart';
import 'package:bbox/app/providers.dart';
import 'package:bbox/core/playback_prefs.dart';
import 'package:bbox/core/storage.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  test('padrões', () {
    const p = PlaybackPrefs.defaults;
    expect(p.latency, LiveLatency.balanced);
    expect(p.fill, isFalse);
    expect(p.subSize, SubSize.medium);
    expect(p.subColor, SubColor.white);
    expect(p.subBackground, SubBackground.outline);
    expect(p.normalizeAudio, isFalse);
    expect(p.decoder, VideoDecoder.hardware);
  });

  test('JSON ida e volta; vazio ou desconhecido vira padrão', () {
    final p = PlaybackPrefs.defaults.copyWith(
      latency: LiveLatency.aggressive,
      fill: true,
      subSize: SubSize.xlarge,
      subColor: SubColor.yellow,
      subBackground: SubBackground.box,
      normalizeAudio: true,
      skip: SkipMode.auto,
      decoder: VideoDecoder.software,
    );
    final back = PlaybackPrefs.fromJson(p.toJson());
    expect(back.decoder, VideoDecoder.software);
    expect(PlaybackPrefs.fromJson(const {}).decoder, VideoDecoder.hardware);
    expect(back.skip, SkipMode.auto);
    expect(PlaybackPrefs.fromJson(const {}).skip, SkipMode.ask);
    expect(back.latency, LiveLatency.aggressive);
    expect(back.fill, isTrue);
    expect(back.subSize, SubSize.xlarge);
    expect(back.subColor, SubColor.yellow);
    expect(back.subBackground, SubBackground.box);
    expect(back.normalizeAudio, isTrue);
    final d = PlaybackPrefs.fromJson(const {'latency': 'turbo', 'fill': 'x'});
    expect(d.latency, LiveLatency.balanced);
    expect(
      PlaybackPrefs.fromJson(const {'latency': 'off'}).latency,
      LiveLatency.off,
    );
    expect(d.fill, isFalse);
    expect(PlaybackPrefs.fromJson(const {}).subSize, SubSize.medium);
  });

  test('mpvOptions', () {
    const light = {
      'framedrop': 'decoder+vo',
      'vd-lavc-skiploopfilter': 'nonref',
    };
    final off = PlaybackPrefs.defaults.copyWith(latency: LiveLatency.off);
    expect(mpvOptions(off, live: true), light, reason: 'ao vivo sempre leve');
    expect(mpvOptions(off, live: false), isEmpty);
    final bal = off.copyWith(latency: LiveLatency.balanced);
    expect(mpvOptions(bal, live: true), light, reason: 'não limita o cache');
    expect(mpvOptions(bal, live: false), isEmpty, reason: 'só ao vivo');
    final agg = off.copyWith(latency: LiveLatency.aggressive);
    // Não troca a lista demuxer-lavf-o do media_kit; perfil é comando.
    expect(mpvOptions(agg, live: true), {...light, 'vd-lavc-threads': '0'});
    expect(mpvCommands(agg, live: true), [
      ['apply-profile', 'low-latency'],
    ]);
    expect(mpvCommands(agg, live: false), isEmpty);
    expect(mpvCommands(bal, live: true), isEmpty);
    final vol = off.copyWith(normalizeAudio: true);
    expect(mpvOptions(vol, live: false), {
      'af': 'lavfi=[dynaudnorm=f=250:g=9]',
    });
    expect(mpvOptions(vol, live: true)['af'], 'lavfi=[dynaudnorm=f=250:g=9]');
  });

  test('liveTargetSecs', () {
    const d = PlaybackPrefs.defaults;
    expect(liveTargetSecs(d.copyWith(latency: LiveLatency.off)), isNull);
    expect(liveTargetSecs(d.copyWith(latency: LiveLatency.balanced)), 8);
    expect(liveTargetSecs(d.copyWith(latency: LiveLatency.aggressive)), 4);
  });

  test('subtitleStyle e videoFit', () {
    const d = PlaybackPrefs.defaults;
    expect(subtitleStyle(d).fontSize, 32);
    expect(subtitleStyle(d).color, const Color(0xFFFFFFFF));
    expect(subtitleStyle(d).shadows, isNotEmpty);
    expect(subtitleStyle(d).backgroundColor, isNull);
    expect(subtitleStyle(d.copyWith(subSize: SubSize.small)).fontSize, 24);
    expect(subtitleStyle(d.copyWith(subSize: SubSize.large)).fontSize, 42);
    expect(subtitleStyle(d.copyWith(subSize: SubSize.xlarge)).fontSize, 54);
    expect(
      subtitleStyle(d.copyWith(subColor: SubColor.yellow)).color,
      const Color(0xFFFFE14D),
    );
    final none = subtitleStyle(d.copyWith(subBackground: SubBackground.none));
    expect(none.shadows ?? const [], isEmpty);
    expect(none.backgroundColor, isNull);
    final box = subtitleStyle(d.copyWith(subBackground: SubBackground.box));
    expect(box.backgroundColor, const Color(0x99000000));
    expect(videoFit(d), BoxFit.contain);
    expect(videoFit(d.copyWith(fill: true)), BoxFit.cover);
  });

  test('storage: ida e volta e arquivo corrompido', () async {
    final dir = Directory.systemTemp.createTempSync('bbox_pb');
    addTearDown(() => dir.deleteSync(recursive: true));
    final s = Storage(dir);
    expect((await s.loadPlayback()).latency, LiveLatency.balanced);
    await s.savePlayback(
      PlaybackPrefs.defaults.copyWith(latency: LiveLatency.aggressive),
    );
    expect((await s.loadPlayback()).latency, LiveLatency.aggressive);
    File('${dir.path}/playback.json').writeAsStringSync('{lixo');
    expect((await s.loadPlayback()).latency, LiveLatency.balanced);
  });

  test('provider change grava', () async {
    final storage = MemoryStorage();
    final c = ProviderContainer(
      overrides: [storageProvider.overrideWith((ref) async => storage)],
    );
    addTearDown(c.dispose);
    await c.read(playbackPrefsProvider.future);
    await c
        .read(playbackPrefsProvider.notifier)
        .change((p) => p.copyWith(fill: true));
    expect(storage.playback.fill, isTrue);
    expect(c.read(playbackPrefsProvider).value!.fill, isTrue);
  });
}
