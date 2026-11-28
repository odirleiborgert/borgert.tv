import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../app/brand.dart';
import 'focusable_tile.dart';

/// Pastas onde a TV Box procura listas (.m3u/.m3u8) por conta própria:
/// muitas não têm o seletor de arquivos do Android.
Future<List<Directory>> listFolders() async {
  final dirs = <Directory>[];
  try {
    final own = await getExternalStorageDirectory();
    if (own != null) dirs.add(own);
  } catch (_) {}
  dirs.add(Directory('/storage/emulated/0/Download'));
  return dirs;
}

/// Listas encontradas nas pastas, mais novas primeiro.
Future<List<File>> findListFiles(List<Directory> dirs) async {
  final found = <File>[];
  for (final d in dirs) {
    try {
      await for (final e in d.list()) {
        final n = e.path.toLowerCase();
        if (e is File && (n.endsWith('.m3u') || n.endsWith('.m3u8'))) {
          found.add(e);
        }
      }
    } catch (_) {
      // Pasta que não existe ou sem permissão.
    }
  }
  found.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
  return found;
}

Future<String?> _systemPicker() async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['m3u', 'm3u8'],
  );
  return files.isEmpty ? null : files.first.path;
}

String _size(int bytes) => bytes >= 1024 * 1024
    ? '${(bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB'
    : '${(bytes / 1024).ceil()} KB';

/// Escolhe um arquivo de lista. No Android mostra primeiro as listas achadas
/// no aparelho (e o seletor do sistema como alternativa).
Future<String?> pickListFile(BuildContext context) async {
  if (!Platform.isAndroid) return _systemPicker();
  final dirs = await listFolders();
  final files = await findListFiles(dirs);
  if (!context.mounted) return null;
  final picked = await showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Escolher arquivo'),
      children: [
        if (files.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(
              'Nenhuma lista .m3u encontrada. Copie o arquivo para a pasta '
              'Download ou para ${dirs.first.path}.',
              style: const TextStyle(color: Brand.textSecondary),
            ),
          ),
        for (final (i, f) in files.indexed)
          SimpleDialogOption(
            child: FocusableTile(
              autofocus: i == 0,
              onSelect: () => Navigator.pop(ctx, f.path),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    const Icon(Icons.list_alt, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Text(f.uri.pathSegments.last)),
                    Text(
                      _size(f.lengthSync()),
                      style: const TextStyle(color: Brand.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        SimpleDialogOption(
          child: FocusableTile(
            autofocus: files.isEmpty,
            onSelect: () => Navigator.pop(ctx, ''),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.folder_open, size: 20),
                  SizedBox(width: 10),
                  Text('Procurar em outro lugar…'),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
  if (picked == null) return null;
  if (picked.isEmpty) return _systemPicker();
  return picked;
}
