import 'package:bbox/core/vod/title_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('filme com ano, versão e qualidade', () {
    final t = parseTitle('Sintel (2010) [Dublado] 4K');
    expect(t.name, 'Sintel');
    expect(t.year, 2010);
    expect(t.tags, ['Dublado', '4K']);
    expect(versionLabel(t.tags), 'Dublado · 4K');
    expect(t.isEpisode, isFalse);
  });

  test('episódios em vários formatos', () {
    void ep(String raw, String name, int s, int e) {
      final t = parseTitle(raw);
      expect(t.isEpisode, isTrue, reason: raw);
      expect(t.name, name, reason: raw);
      expect(t.season, s, reason: raw);
      expect(t.episode, e, reason: raw);
    }

    ep('Breaking Bad S01 E03 Legendado', 'Breaking Bad', 1, 3);
    ep('Dark 2x05', 'Dark', 2, 5);
    ep('Lost T01E01', 'Lost', 1, 1);
    ep('The Office S1E1', 'The Office', 1, 1);
    ep('Friends.S02.E10.720p', 'Friends', 2, 10);
    ep('Round 6 - S01E09 [Dual]', 'Round 6', 1, 9);
  });

  test('sem marcador → Original', () {
    expect(versionLabel(parseTitle('Matrix').tags), 'Original');
  });

  test('legendado e dual', () {
    expect(parseTitle('Duna (2021) Legendado').tags, ['Legendado']);
    expect(parseTitle('Duna 2021 DUAL 1080p').tags, ['Dual', '1080p']);
    expect(parseTitle('Duna 2021 DUAL 1080p').year, 2021);
  });

  test('chave ignora acentos e caixa', () {
    expect(parseTitle('Ação Total').key, parseTitle('acao total').key);
    expect(
      parseTitle('Ação Total (1990)').key,
      isNot(parseTitle('Ação Total').key),
    );
  });

  test('parêntese grudado na palavra faz parte do nome', () {
    final t = parseTitle('(Des)encontro Perfeito (2015) [Dublado]');
    expect(t.name, '(Des)encontro Perfeito');
    expect(t.year, 2015);
    expect(parseTitle('(des)conhecidos [Dublado]').name, '(des)conhecidos');
    expect(parseTitle('Amigo(s) de Verdade').name, 'Amigo(s) de Verdade');
    // Anotação solta entre parênteses continua saindo.
    expect(parseTitle('Duna (Legendado)').name, 'Duna');
    expect(parseTitle('Duna (Versão Estendida) 2021').name, 'Duna');
  });

  test('número no nome não vira ano por engano', () {
    final t = parseTitle('2001 Uma Odisseia no Espaço (1968)');
    expect(t.year, 1968);
    expect(t.name, '2001 Uma Odisseia no Espaço');
    expect(parseTitle('1917').name, '1917');
  });
}
