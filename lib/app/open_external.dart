import 'dart:io' show Platform, Process;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _device = MethodChannel('bbox/device');

/// Abre um link do YouTube fora do app: no Android, no app do YouTube
/// (o de TV, senão o de celular, senão quem abrir links); no Windows, no
/// navegador. Devolve false se não houver como abrir.
Future<bool> openYoutubeExternally(String url) async {
  if (Platform.isAndroid) {
    try {
      return await _device.invokeMethod<bool>('openYoutube', url) ?? false;
    } catch (_) {
      return false;
    }
  }
  if (Platform.isWindows) {
    // rundll32 entrega o link inteiro ao navegador padrão (o "start" do cmd
    // cortaria no "&" do "&list=").
    try {
      final r = await Process.run('rundll32', [
        'url.dll,FileProtocolHandler',
        url,
      ]);
      return r.exitCode == 0;
    } catch (_) {
      return false;
    }
  }
  final opener = Platform.isMacOS ? 'open' : 'xdg-open';
  try {
    return (await Process.run(opener, [url])).exitCode == 0;
  } catch (_) {
    return false;
  }
}

/// Como abrir o YouTube (substituível nos testes).
final openYoutubeProvider = Provider<Future<bool> Function(String)>(
  (ref) => openYoutubeExternally,
);
