// Gera os PNGs do ícone e do banner da TV do Borgertflix, nas cores da marca.
// Rodar: flutter test tool/render_icon_test.dart
// Depois: dart run flutter_launcher_icons (copia para o Android); o .ico do
// Windows e o banner da TV saem direto daqui.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bbox/app/brand.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fonte Roboto do cache do Flutter, a mesma que o Android usa no app.
Future<void> loadRoboto() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? r'C:\dev\flutter';
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final f in [
    'roboto-black.ttf',
    'roboto-bold.ttf',
    'roboto-regular.ttf',
  ]) {
    final file = File('$dir/$f');
    expect(file.existsSync(), isTrue, reason: file.path);
    final b = file.readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(b.buffer)));
  }
  await loader.load();
  final bebas = FontLoader('BebasNeue');
  final b = File('assets/fonts/BebasNeue-Regular.ttf').readAsBytesSync();
  bebas.addFont(Future.value(ByteData.view(b.buffer)));
  await bebas.load();
}

/// "B" vermelho na letra do logotipo (Bebas Neue engrossada), centrado em
/// [box]; [box] é a altura da letra.
void drawB(Canvas c, Rect box) {
  final h = box.height;
  TextPainter paint(Paint? stroke) => TextPainter(
    text: TextSpan(
      text: 'B',
      style: TextStyle(
        fontFamily: 'BebasNeue',
        fontSize: h / 0.7,
        height: 1,
        color: stroke == null ? Brand.accent : null,
        foreground: stroke,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final fill = paint(null);
  final outline = paint(
    Paint()
      ..color = Brand.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.05
      ..strokeJoin = StrokeJoin.miter,
  );
  // Centra a maiúscula (não a caixa da fonte): a base fica na linha de base
  // e a altura da maiúscula é [h].
  final baseline = fill.computeDistanceToActualBaseline(
    TextBaseline.alphabetic,
  );
  final at = Offset(
    box.center.dx - fill.width / 2,
    box.center.dy + h / 2 - baseline,
  );
  outline.paint(c, at);
  fill.paint(c, at);
}

Future<Uint8List> png(int w, int h, void Function(Canvas) paint) async {
  final rec = ui.PictureRecorder();
  paint(Canvas(rec));
  final img = await rec.endRecording().toImage(w, h);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

Future<void> save(
  int w,
  int h,
  void Function(Canvas) paint,
  String path,
) async => File(path).writeAsBytesSync(await png(w, h, paint));

/// Ícone completo de [s] pixels: fundo grafite arredondado e o B vermelho.
void drawIcon(Canvas c, double s) {
  final full = Rect.fromLTWH(0, 0, s, s);
  c.drawRRect(
    RRect.fromRectAndRadius(full, Radius.circular(s * 0.22)),
    Paint()..color = Brand.background,
  );
  drawB(
    c,
    Rect.fromCenter(center: full.center, width: s * 0.6, height: s * 0.56),
  );
}

/// .ico do Windows com um PNG desenhado em cada tamanho (fica nítido no
/// explorador, na barra de tarefas e no título da janela).
Future<void> saveIco(String path) async {
  const sizes = [16, 24, 32, 48, 64, 128, 256];
  final images = [
    for (final n in sizes) await png(n, n, (c) => drawIcon(c, n.toDouble())),
  ];
  final out = BytesBuilder();
  final head = ByteData(6)
    ..setUint16(2, 1, Endian.little)
    ..setUint16(4, sizes.length, Endian.little);
  out.add(head.buffer.asUint8List());
  var offset = 6 + 16 * sizes.length;
  for (var i = 0; i < sizes.length; i++) {
    final n = sizes[i] == 256 ? 0 : sizes[i];
    final e = ByteData(16)
      ..setUint8(0, n)
      ..setUint8(1, n)
      ..setUint16(4, 1, Endian.little)
      ..setUint16(6, 32, Endian.little)
      ..setUint32(8, images[i].length, Endian.little)
      ..setUint32(12, offset, Endian.little);
    out.add(e.buffer.asUint8List());
    offset += images[i].length;
  }
  for (final img in images) {
    out.add(img);
  }
  File(path).writeAsBytesSync(out.toBytes());
}

void main() {
  testWidgets('gera ícone, foreground adaptativo e banner', (tester) async {
    await tester.runAsync(loadRoboto);
    const s = 1024.0;
    const full = Rect.fromLTWH(0, 0, s, s);

    await tester.runAsync(() async {
      // Ícone completo (Windows, Android antigo): fundo grafite arredondado.
      await save(1024, 1024, (c) => drawIcon(c, s), 'assets/icon/icon.png');
      await saveIco('windows/runner/resources/app_icon.ico');

      // Foreground adaptativo: só o B, dentro da zona segura.
      await save(1024, 1024, (c) {
        drawB(
          c,
          Rect.fromCenter(
            center: full.center,
            width: s * 0.44,
            height: s * 0.44,
          ),
        );
      }, 'assets/icon/icon_foreground.png');
    });

    // Banner da TV 320×180: o logotipo do app sobre o fundo grafite.
    final key = GlobalKey();
    tester.view.physicalSize = const Size(320, 180);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: const ColoredBox(
          color: Brand.background,
          child: Center(
            child: DefaultTextStyle(
              style: TextStyle(fontFamily: 'Roboto'),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: BrandLogo(size: 44),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await boundary.toImage();
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('assets/icon/banner.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
      expect(img.width, 320);
      expect(img.height, 180);
    });
  });
}
