import 'dart:typed_data';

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
  return const [];
}
