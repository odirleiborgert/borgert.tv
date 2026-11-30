import 'dart:io';

import 'package:bbox/widgets/pick_list_file.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('acha só .m3u/.m3u8 e ignora pasta que não existe', () async {
    final d = Directory.systemTemp.createTempSync('listas');
    addTearDown(() => d.deleteSync(recursive: true));
    File('${d.path}/canais.m3u8').writeAsStringSync('#EXTM3U');
    File('${d.path}/FILMES.M3U').writeAsStringSync('#EXTM3U');
    File('${d.path}/notas.txt').writeAsStringSync('x');
    final found = await findListFiles([d, Directory('${d.path}/nao-existe')]);
    expect(found.map((f) => f.uri.pathSegments.last).toSet(), {
      'canais.m3u8',
      'FILMES.M3U',
    });
  });
}
