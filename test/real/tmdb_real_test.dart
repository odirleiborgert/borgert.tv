import 'package:bbox/core/vod/title_parser.dart';
import 'package:bbox/core/vod/tmdb.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('TMDB real', () async {
    const token = String.fromEnvironment('TMDB_TOKEN');
    // ignore: avoid_print
    print('chave configurada: ${token.isNotEmpty}');
    if (token.isEmpty) return;
    final c = TmdbClient(http.Client(), token);
    for (final raw in [
      'Sintel (2010) [Dublado]',
      'Tears of Steel (2012)',
      'Matrix (1999) Legendado',
      'Cidade de Deus (2002)',
      'O Auto da Compadecida',
    ]) {
      final t = parseTitle(raw);
      final i = await c.movie(t.name, t.year);
      // ignore: avoid_print
      print(
        'FILME $raw → ${i?.title} (${i?.year}) | ${i?.genres.join(', ')} | ${i?.runtime} min | nota ${i?.rating} | pôster ${i?.posterUrl != null} | sinopse ${i?.overview != null} | direção ${i?.crew.join(', ')}',
      );
    }
    for (final raw in ['Dark S01E01', 'Breaking Bad S02E03']) {
      final t = parseTitle(raw);
      final i = await c.tv(t.name, t.year);
      final s = i == null ? null : await c.season(i.id, t.season!);
      // ignore: avoid_print
      print(
        'SÉRIE $raw → ${i?.title} (${i?.year}) | criação ${i?.crew.join(', ')} | ep ${t.episode}: ${s?[t.episode]?.name}',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 1)));
}
