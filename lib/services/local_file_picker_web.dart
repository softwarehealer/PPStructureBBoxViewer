// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:html' as html;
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
  final input = html.FileUploadInputElement()
    ..multiple = true
    ..accept = extensions.map((extension) => '.$extension').join(',');

  input.click();
  await input.onChange.first;

  final files = input.files;
  if (files == null || files.isEmpty) return const [];

  final picked = <LocalPickedFile>[];
  for (final file in files) {
    picked.add(
      LocalPickedFile(
        name: file.name,
        path: null,
        bytes: await _readFile(file),
      ),
    );
  }

  return picked;
}

Future<Uint8List> _readFile(html.File file) {
  final completer = Completer<Uint8List>();
  final reader = html.FileReader();
  reader.onError.first.then((_) {
    completer.completeError(reader.error ?? StateError('Unable to read file'));
  });
  reader.onLoad.first.then((_) {
    final result = reader.result;
    if (result is Uint8List) {
      completer.complete(result);
    } else if (result is ByteBuffer) {
      completer.complete(Uint8List.view(result));
    } else {
      completer.completeError(
        StateError('Unsupported file reader result: ${result.runtimeType}'),
      );
    }
  });
  reader.readAsArrayBuffer(file);
  return completer.future;
}
