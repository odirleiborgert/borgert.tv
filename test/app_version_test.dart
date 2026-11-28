import 'dart:io';

import 'package:bbox/features/lists/lists_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('versão do Sobre é a do pubspec.yaml', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('version:'));
    final name = line.substring('version:'.length).trim().split('+').first;
    expect(kAppVersion, name);
  });
}
