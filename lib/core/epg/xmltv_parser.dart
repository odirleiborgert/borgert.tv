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
  final r = XmltvReader(from: from, to: to);
  parseEvents(xml).forEach(r.add);
  return r.finish();
}

/// Leitura evento a evento (o guia pode ter centenas de MB: nunca fica todo
/// na memória). [select] é chamado uma vez, ao chegar o primeiro programa,
/// com os canais lidos até ali; devolve o filtro dos programas a guardar
/// (null = todos).
class XmltvReader {
  XmltvReader({required this.from, required this.to, this.select});
  final DateTime from, to;
  final bool Function(String id) Function(Map<String, List<String>> names)?
  select;

  final _names = <String, List<String>>{};
  final _progs = <String, List<Programme>>{};
  bool Function(String id)? _keep;
  bool _selected = false;

  String? _channelId; // dentro de <channel>
  String? _progChannel; // dentro de <programme>
  DateTime? _start, _stop;
  String? _title, _desc;
  String? _field; // 'display-name' | 'title' | 'desc'
  final _text = StringBuffer();

  static String? _attr(XmlStartElementEvent e, String name) {
    for (final a in e.attributes) {
      if (a.name == name) return a.value;
    }
    return null;
  }

  void add(XmlEvent ev) {
    if (ev is XmlStartElementEvent) {
      switch (ev.name) {
        case 'channel':
          _channelId = _attr(ev, 'id');
        case 'programme':
          if (!_selected) {
            _selected = true;
            _keep = select?.call(_names);
          }
          final c = _attr(ev, 'channel');
          final keep = _keep;
          // Canal fora da lista: nem lê o programa.
          _progChannel = c != null && (keep == null || keep(c)) ? c : null;
          if (_progChannel == null) return;
          final s = _attr(ev, 'start'), e = _attr(ev, 'stop');
          try {
            _start = s == null ? null : parseXmltvTime(s);
            _stop = e == null ? null : parseXmltvTime(e);
          } catch (_) {
            _start = _stop = null;
          }
          _title = _desc = null;
        case 'display-name' || 'title' || 'desc':
          if (!ev.isSelfClosing &&
              (_channelId != null || _progChannel != null)) {
            _field = ev.name;
            _text.clear();
          }
      }
    } else if (_field != null && ev is XmlTextEvent) {
      _text.write(ev.value);
    } else if (_field != null && ev is XmlCDATAEvent) {
      _text.write(ev.value);
    } else if (ev is XmlEndElementEvent) {
      if (ev.name == _field) {
        final v = _text.toString().trim();
        _text.clear();
        if (v.isNotEmpty) {
          if (_field == 'display-name' && _channelId != null) {
            (_names[_channelId!] ??= []).add(v);
          } else if (_field == 'title') {
            _title ??= v;
          } else if (_field == 'desc') {
            // Limita o tamanho: o cache precisa caber bem em TV Box fraca.
            _desc ??= v.length > 300 ? v.substring(0, 300) : v;
          }
        }
        _field = null;
      } else if (ev.name == 'channel') {
        _channelId = null;
      } else if (ev.name == 'programme') {
        final s = _start, e = _stop, t = _title, c = _progChannel;
        if (c != null &&
            s != null &&
            e != null &&
            t != null &&
            !_placeholderTitles.contains(t.toLowerCase()) &&
            e.isAfter(from) &&
            s.isBefore(to)) {
          (_progs[c] ??= []).add(
            Programme(start: s, stop: e, title: t, description: _desc),
          );
        }
        _progChannel = null;
      }
    }
  }

  XmltvData finish() {
    for (final list in _progs.values) {
      list.sort((a, b) => a.start.compareTo(b.start));
    }
    return XmltvData(channelNames: _names, programmes: _progs);
  }
}
