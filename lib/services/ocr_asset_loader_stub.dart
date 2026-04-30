import 'package:flutter/services.dart';

Future<String> loadOcrJsonText(String assetPath) {
  return rootBundle.loadString(assetPath, cache: false);
}
