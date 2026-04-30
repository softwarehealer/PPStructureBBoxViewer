import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

Future<String> loadOcrJsonText(String assetPath) async {
  final isFlutterTest = Platform.environment.containsKey('FLUTTER_TEST');

  if (kDebugMode && !isFlutterTest) {
    final file = await _findLocalAssetFile(assetPath);
    if (file != null) {
      return file.readAsString();
    }
  }

  return rootBundle.loadString(assetPath, cache: false);
}

Future<File?> _findLocalAssetFile(String assetPath) async {
  final candidates = <File>[
    File(assetPath),
    File(Directory.current.uri.resolve(assetPath).toFilePath()),
  ];

  final pwd = Platform.environment['PWD'];
  if (pwd != null && pwd.isNotEmpty) {
    candidates.add(File(Directory(pwd).uri.resolve(assetPath).toFilePath()));
  }

  for (final root in _ancestorDirectories(Directory.current)) {
    candidates.add(File(root.uri.resolve(assetPath).toFilePath()));
  }

  for (final root in _ancestorDirectories(
    File(Platform.resolvedExecutable).parent,
  )) {
    candidates.add(File(root.uri.resolve(assetPath).toFilePath()));
  }

  final seen = <String>{};
  for (final file in candidates) {
    final path = file.absolute.path;
    if (!seen.add(path)) continue;
    if (await file.exists()) return file;
  }

  return null;
}

Iterable<Directory> _ancestorDirectories(Directory start) sync* {
  var current = start.absolute;

  while (true) {
    yield current;

    final parent = current.parent.absolute;
    if (parent.path == current.path) return;
    current = parent;
  }
}
