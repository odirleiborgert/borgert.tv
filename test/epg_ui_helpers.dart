import 'package:bbox/core/epg/epg_guide.dart';
import 'package:bbox/core/epg/programme.dart';

/// Horários locais de 26/11/2026; "agora" = 20:30.
DateTime at(int h, [int m = 0]) => DateTime(2026, 11, 26, h, m);
final epgNow = at(20, 30);

EpgGuide sampleGuide() => EpgGuide(
      sourceUrl: 'http://g/e.xml',
      fetchedAt: epgNow,
      byChannel: {
        'http://e1': [
          Programme(start: at(19), stop: at(20), title: 'Pré-jogo'),
          Programme(start: at(20), stop: at(21), title: 'Jornal da Band'),
          Programme(start: at(21), stop: at(23), title: 'Futebol'),
        ],
      },
    );
