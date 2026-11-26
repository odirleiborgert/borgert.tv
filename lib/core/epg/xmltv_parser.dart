import 'package:xml/xml_events.dart';

import 'programme.dart';

class XmltvData {
  const XmltvData({required this.channelNames, required this.programmes});

  /// id do canal no guia → nomes exibidos.
  final Map<String, List<String>> channelNames;

  /// id do canal no guia → programas ordenados por início.
  final Map<String, List<Programme>> programmes;
}

/// Títulos que alguns guias usam quando não têm dados.
const _placeholderTitles = {
  'no data',
  'sem dados',
  'no information',
  'sem informação',
};

/// "YYYYMMDDhhmmss ±hhmm" → UTC. Sem fuso, assume UTC.
DateTime parseXmltvTime(String s) {
  final t = s.trim();
  int n(int a, int b) => int.parse(t.substring(a, b));
  var dt = DateTime.utc(
    n(0, 4),
    n(4, 6),
    n(6, 8),
    n(8, 10),
    n(10, 12),
    t.length >= 14 ? n(12, 14) : 0,
  );
  final tz = RegExp(r'([+-])(\d{2})(\d{2})$').firstMatch(t);
  if (tz != null && t.length > 14) {
    final offset = Duration(
      hours: int.parse(tz[2]!),
      minutes: int.parse(tz[3]!),
    );
    dt = tz[1] == '+' ? dt.subtract(offset) : dt.add(offset);
  }
  return dt;
}

/// Lê um XMLTV mantendo só programas que cruzam a janela [from, to).
XmltvData parseXmltv(
  String xml, {
  required DateTime from,
  required DateTime to,
}) {
  final names = <String, List<String>>{};
  final progs = <String, List<Programme>>{};

  String? channelId; // dentro de <channel>
  String? progChannel; // dentro de <programme>
  DateTime? start, stop;
  String? title, desc;
  String? field; // 'display-name' | 'title' | 'desc'
  final text = StringBuffer();

  String? attr(XmlStartElementEvent e, String name) {
    for (final a in e.attributes) {
      if (a.name == name) return a.value;
    }
    return null;
  }

  for (final ev in parseEvents(xml)) {
    if (ev is XmlStartElementEvent) {
      switch (ev.name) {
        case 'channel':
          channelId = attr(ev, 'id');
        case 'programme':
          progChannel = attr(ev, 'channel');
          final s = attr(ev, 'start'), e = attr(ev, 'stop');
          try {
            start = s == null ? null : parseXmltvTime(s);
            stop = e == null ? null : parseXmltvTime(e);
          } catch (_) {
            start = stop = null;
          }
          title = desc = null;
        case 'display-name' || 'title' || 'desc':
          if (!ev.isSelfClosing && (channelId != null || progChannel != null)) {
            field = ev.name;
            text.clear();
          }
      }
    } else if (field != null && ev is XmlTextEvent) {
      text.write(ev.value);
    } else if (field != null && ev is XmlCDATAEvent) {
      text.write(ev.value);
    } else if (ev is XmlEndElementEvent) {
      if (ev.name == field) {
        final v = text.toString().trim();
        if (v.isNotEmpty) {
          if (field == 'display-name' && channelId != null) {
            (names[channelId] ??= []).add(v);
          } else if (field == 'title') {
            title ??= v;
          } else if (field == 'desc') {
            // Limita o tamanho: o cache precisa caber bem em TV Box fraca.
            desc ??= v.length > 300 ? v.substring(0, 300) : v;
          }
        }
        field = null;
      } else if (ev.name == 'channel') {
        channelId = null;
      } else if (ev.name == 'programme') {
        final s = start, e = stop, t = title, c = progChannel;
        if (c != null &&
            s != null &&
            e != null &&
            t != null &&
            !_placeholderTitles.contains(t.toLowerCase()) &&
            e.isAfter(from) &&
            s.isBefore(to)) {
          (progs[c] ??= []).add(
            Programme(start: s, stop: e, title: t, description: desc),
          );
        }
        progChannel = null;
      }
    }
  }

  for (final list in progs.values) {
    list.sort((a, b) => a.start.compareTo(b.start));
  }
  return XmltvData(channelNames: names, programmes: progs);
}
