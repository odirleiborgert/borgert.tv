// Gera os PNGs do ícone e do banner do Bbox.
// Rodar: flutter test tool/render_icon_test.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const accent = Color(0xFF00D9A3);
const accentDark = Color(0xFF0077B6);
const ink = Color(0xFF04121C);

/// "b" geométrico: haste arredondada + anel. [box] = área do glifo.
void drawB(Canvas c, Rect box, Color color) {
  final w = box.width * 0.27; // espessura do traço
  final p = Paint()..color = color;
  final ringR = box.width * 0.34;
  final center = Offset(box.left + w / 2 + ringR, box.bottom - ringR - w / 2);
  // haste
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(box.left, box.top, w, box.height),
      Radius.circular(w / 2),
    ),
    p,
  );
  // anel
  c.drawCircle(
    center,
    ringR,
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w,
  );
}

void drawO(Canvas c, Rect box, Color color) {
  final w = box.width * 0.27;
  final r = box.width * 0.34;
  c.drawCircle(
    Offset(box.left + w / 2 + r, box.bottom - r - w / 2),
    r,
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w,
  );
}

void drawX(Canvas c, Rect box, Color color) {
  final w = box.width * 0.27;
  final r = box.width * 0.34;
  final size = 2 * r + w;
  final sq = Rect.fromLTWH(box.left, box.bottom - size, size, size).deflate(w / 2);
  final p = Paint()
    ..color = color
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;
  c.drawLine(sq.topLeft, sq.bottomRight, p);
  c.drawLine(sq.bottomLeft, sq.topRight, p);
}

Paint gradientPaint(Rect r) => Paint()
  ..shader = ui.Gradient.linear(r.topLeft, r.bottomRight, [accent, accentDark]);

Future<void> save(int w, int h, void Function(Canvas) paint, String path) async {
  final rec = ui.PictureRecorder();
  paint(Canvas(rec));
  final img = await rec.endRecording().toImage(w, h);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
  expect(img.width, w);
  expect(img.height, h);
}

/// Glifo centralizado opticamente em [area].
Rect glyphBox(Rect area, double scale) {
  final h = area.height * scale;
  final wGlyph = h * 0.62;
  return Rect.fromCenter(center: area.center.translate(h * 0.02, 0), width: wGlyph, height: h);
}

void main() {
  test('gera ícone, foreground adaptativo e banner', () async {
    await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
      const s = 1024.0;
      // Ícone completo (Windows, Android antigo).
      await save(1024, 1024, (c) {
        final r = const Rect.fromLTWH(0, 0, s, s);
        c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(s * 0.22)), gradientPaint(r));
        drawB(c, glyphBox(r, 0.6), ink);
      }, 'assets/icon/icon.png');

      // Foreground adaptativo: só o glifo, dentro da zona segura (66 %).
      await save(1024, 1024, (c) {
        final r = const Rect.fromLTWH(0, 0, s, s);
        drawB(c, glyphBox(r, 0.42), ink);
      }, 'assets/icon/icon_foreground.png');

      // Banner Android TV 320×180: degradê + "bbox".
      await save(320, 180, (c) {
        const r = Rect.fromLTWH(0, 0, 320, 180);
        c.drawRect(r, gradientPaint(r));
        const h = 74.0;
        const gw = h * 0.62;
        const gap = h * 0.10;
        final total = gw * 4 + gap * 3;
        var x = (320 - total) / 2;
        const top = (180 - h) / 2;
        for (final f in [drawB, drawB, drawO, drawX]) {
          f(c, Rect.fromLTWH(x, top, gw, h), ink);
          x += gw + gap;
        }
      }, 'assets/icon/banner.png');
    });
    expect(math.pi > 3, isTrue);
  });
}
