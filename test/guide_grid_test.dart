import 'package:bbox/core/epg/guide_grid.dart';
import 'package:bbox/core/epg/programme.dart';
import 'package:flutter_test/flutter_test.dart';

Programme prog(String t, DateTime a, int minutes) => Programme(
  start: a,
  stop: a.add(Duration(minutes: minutes)),
  title: t,
);

void main() {
  final base = DateTime(2026, 11, 28, 14);
  final row = [
    prog('A', base.subtract(const Duration(hours: 1)), 90), // 13:00–14:30
    prog('B', base.add(const Duration(minutes: 30)), 60), // 14:30–15:30
    prog('C', base.add(const Duration(minutes: 90)), 30), // 15:30–16:00
    prog('Z', base.add(const Duration(hours: 13)), 30), // fora da janela
  ];

  test('início da grade e régua', () {
    expect(
      gridStart(DateTime(2026, 11, 28, 14, 47)),
      DateTime(2026, 11, 28, 14),
    );
    expect(
      gridStart(DateTime(2026, 11, 28, 14, 10)),
      DateTime(2026, 11, 28, 13, 30),
    );
    final slots = gridSlots(base);
    expect(slots.length, 24);
    expect(slots[1], base.add(const Duration(minutes: 30)));
  });

  test('programas na janela e no horário', () {
    expect([for (final p in programmesIn(row, base)) p.title], ['A', 'B', 'C']);
    expect(programmeAt(row, base)?.title, 'A');
    expect(programmeAt(row, base.add(const Duration(minutes: 45)))?.title, 'B');
    expect(programmeAt(row, base.add(const Duration(hours: 3))), isNull);
  });

  test('vizinhos', () {
    final a = row[0], b = row[1];
    expect(neighbour(row, a, base, forward: true)?.title, 'B');
    expect(neighbour(row, b, base, forward: false)?.title, 'A');
    expect(neighbour(row, a, base, forward: false), isNull);
    // Sem programa no cursor: o próximo depois do horário.
    expect(
      neighbour(
        row,
        null,
        base.add(const Duration(minutes: 100)),
        forward: true,
      )?.title,
      'Z',
    );
  });

  test('cursor não fica antes da grade', () {
    expect(cursorFor(row[0], base), base);
    expect(cursorFor(row[1], base), row[1].start);
  });
}
