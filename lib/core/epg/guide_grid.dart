import 'programme.dart';

/// Tamanho da janela da grade.
const kGridSpan = Duration(hours: 12);
const kGridSlot = Duration(minutes: 30);

/// Início da grade: a meia hora atual menos meia hora (14:47 → 14:00).
DateTime gridStart(DateTime now) {
  final l = now.toLocal();
  final floored = DateTime(
    l.year,
    l.month,
    l.day,
    l.hour,
    l.minute < 30 ? 0 : 30,
  );
  return floored.subtract(kGridSlot);
}

/// Marcas da régua (de meia em meia hora) dentro da janela.
List<DateTime> gridSlots(DateTime start) => [
  for (var t = start; t.isBefore(start.add(kGridSpan)); t = t.add(kGridSlot)) t,
];

/// Programas que aparecem na janela [start, start + 12 h).
List<Programme> programmesIn(List<Programme> all, DateTime start) {
  final end = start.add(kGridSpan);
  return [
    for (final p in all)
      if (p.stop.isAfter(start) && p.start.isBefore(end)) p,
  ];
}

/// Programa que está passando em [t] (o último que começou, se sobrepostos).
Programme? programmeAt(List<Programme> row, DateTime t) {
  Programme? found;
  for (final p in row) {
    if (p.start.isAfter(t)) break;
    if (t.isBefore(p.stop)) found = p;
  }
  return found;
}

/// Programa vizinho na linha: [forward] o próximo depois de [current] (ou
/// depois de [t] se não houver programa ali), senão o anterior.
Programme? neighbour(
  List<Programme> row,
  Programme? current,
  DateTime t, {
  required bool forward,
}) {
  if (forward) {
    final after = current?.start ?? t;
    for (final p in row) {
      if (p.start.isAfter(after)) return p;
    }
    return null;
  }
  final before = current?.start ?? t;
  Programme? found;
  for (final p in row) {
    if (!p.start.isBefore(before)) break;
    found = p;
  }
  return found;
}

/// Ponto do cursor ao entrar num programa: o começo, mas nunca antes da grade.
DateTime cursorFor(Programme p, DateTime start) =>
    p.start.isBefore(start) ? start : p.start;
