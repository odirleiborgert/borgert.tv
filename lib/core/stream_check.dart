import 'dart:async';

import 'package:http/http.dart' as http;

import 'channel.dart';

/// Diz se um canal usa vídeo protegido (DRM), que o mpv não toca.
///
/// Abrir um DASH criptografado (cenc) derruba o processo inteiro dentro do
/// libmpv, então o player pergunta antes de abrir. A lista pode avisar
/// (#KODIPROP com chave → [Channel.drm]); se não avisar, um link .mpd tem o
/// manifesto lido e procurado por ContentProtection. HLS não é consultado.
class StreamCheck {
  StreamCheck(this._client, {this.timeout = const Duration(seconds: 5)});

  final http.Client _client;
  final Duration timeout;
  final _cache = <String, bool>{};

  Future<bool> isUnsupported(Channel c) async {
    if (c.drm) return true;
    if (!_isDash(c.url)) return false;
    final cached = _cache[c.url];
    if (cached != null) return cached;
    try {
      final r = await _client
          .get(
            Uri.parse(c.url),
            headers: {
              if (c.userAgent != null) 'User-Agent': c.userAgent!,
              if (c.referrer != null) 'Referer': c.referrer!,
            },
          )
          .timeout(timeout);
      if (r.statusCode >= 400) return false; // o player mostra o erro dele
      final protected = r.body.contains('ContentProtection');
      return _cache[c.url] = protected;
    } catch (_) {
      // Sem resposta: deixa o player tentar (e falhar do jeito normal).
      return false;
    }
  }

  static bool _isDash(String url) {
    final path = Uri.tryParse(url)?.path ?? url;
    return path.toLowerCase().endsWith('.mpd');
  }
}
