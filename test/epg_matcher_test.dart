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

  group('nome tolerante (guias com cidade e "³")', () {
    test('looseChannelName', () {
      expect(
        looseChannelName('São Paulo/SP  The History Channel HD ³'),
        'history',
      );
      expect(looseChannelName('History'), 'history');
      expect(looseChannelName('São Paulo/SP  CNN Brasil HD'), 'cnn');
      expect(looseChannelName('CNN Brasil'), 'cnn');
      expect(looseChannelName('Globo SP'), 'globo');
      expect(looseChannelName('Canal Futura'), 'futura');
      expect(looseChannelName('TV Brasil'), '', reason: 'não sobra nada');
      expect(looseChannelName('SP'), 'sp', reason: 'uma palavra fica');
    });

    final guide = XmltvData(
      channelNames: {
        'Belo.Horizonte/MG..Globo.br': ['Belo Horizonte/MG  Globo'],
        'São.Paulo/SP..Globo.br': ['São Paulo/SP  Globo'],
        'São.Paulo/SP..The.History.Channel.br': [
          'São Paulo/SP  The History Channel',
        ],
        'Band.br': ['Band'],
      },
      programmes: {
        'São.Paulo/SP..Globo.br': const [],
        'São.Paulo/SP..The.History.Channel.br': const [],
        'Band.br': const [],
      },
    );

    test('casa pelo nome tolerante; nome exato continua valendo', () {
      final m = matchChannels([
        ch('History', 'u-h'),
        ch('Band', 'u-b'),
        ch('TV Brasil', 'u-tvb'),
      ], guide);
      expect(m, {
        'u-h': 'São.Paulo/SP..The.History.Channel.br',
        'u-b': 'Band.br',
      });
    });

    test('vários candidatos: o filtro guarda todos', () {
      final keep = wantedIds([ch('Globo SP', 'u-g')], guide.channelNames);
      expect(keep('Belo.Horizonte/MG..Globo.br'), isTrue);
      expect(keep('São.Paulo/SP..Globo.br'), isTrue);
      expect(keep('Band.br'), isFalse);
    });
  });
}
