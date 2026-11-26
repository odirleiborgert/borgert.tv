import 'package:bbox/core/channel.dart';
import 'package:bbox/core/epg/epg_matcher.dart';
import 'package:bbox/core/epg/xmltv_parser.dart';
import 'package:flutter_test/flutter_test.dart';

Channel ch(String name, String url, [String? id]) =>
    Channel(number: 1, name: name, url: url, group: 'G', tvgId: id);

void main() {
  test('normaliza nomes', () {
    expect(normalizeChannelName('BR - Band HD'), 'band');
    expect(normalizeChannelName('Globo (1080p)'), 'globo');
    expect(normalizeChannelName('Récord SP FHD'), 'recordsp');
    expect(normalizeChannelName('BR: SporTV 2'), 'sportv2');
  });

  final data = XmltvData(
    channelNames: {
      'Band.br': ['BR - Band'],
      'AXN.br': ['BR - AXN'],
      'Globo.br': ['Globo'],
    },
    programmes: {},
  );

  test('liga por id exato, id sem sufixo e nome', () {
    final m = matchChannels([
      ch('Globo SP', 'u-globo', 'Globo.br'),
      ch('Band', 'u-band-sd', 'Band.br@SD'),
      ch('Band HD', 'u-band-hd', 'Band.br@HD'),
      ch('AXN HD', 'u-axn'),
      ch('Canal Sem Guia', 'u-nada', 'Nada.br@SD'),
    ], data);
    expect(m, {
      'u-globo': 'Globo.br',
      'u-band-sd': 'Band.br',
      'u-band-hd': 'Band.br',
      'u-axn': 'AXN.br',
    });
  });

  test('não corta marcas de 3 letras como se fossem país', () {
    expect(normalizeChannelName('HBO - Family'), 'hbofamily');
    expect(normalizeChannelName('SBT - SP'), 'sbtsp');
    expect(normalizeChannelName('BR - Band'), 'band');
    expect(normalizeChannelName('PT: RTP 1'), 'rtp1');
  });
}
