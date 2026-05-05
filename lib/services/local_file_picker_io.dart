import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class LocalPickedFile {
  final String name;
  final String? path;
  final Uint8List bytes;

  const LocalPickedFile({
    required this.name,
    required this.path,
    required this.bytes,
  });
}

Future<List<LocalPickedFile>> pickLocalFiles({
  required List<String> extensions,
  required String dialogTitle,
}) async {
  final result = await FilePicker.pickFiles(
    allowMultiple: true,
    type: FileType.any,
    dialogTitle: dialogTitle,
  );
  if (result == null) return const [];

  final normalizedExtensions = extensions
      .map((extension) => extension.toLowerCase())
      .toSet();
  final picked = <LocalPickedFile>[];

  for (final file in result.files) {
    final path = file.path;
    if (path == null) continue;
    final extension = path.split('.').last.toLowerCase();
    if (!normalizedExtensions.contains(extension)) continue;

    picked.add(
      LocalPickedFile(
        name: file.name,
        path: path,
        bytes: await File(path).readAsBytes(),
      ),
    );
  }

  return picked;
}
