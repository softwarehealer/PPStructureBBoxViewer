import 'point.dart';
import 'package:flutter/material.dart';

class OcrItem {
  final String text;
  final double confidence;
  final List<Point> textRegion;

  OcrItem({
    required this.text,
    required this.confidence,
    required this.textRegion,
  });

  factory OcrItem.fromJson(Map<String, dynamic> json) {
    return OcrItem(
      text: json['text'],
      confidence: (json['confidence'] as num).toDouble(),
      textRegion: (json['text_region'] as List)
          .map((e) => Point.fromJson(e))
          .toList(),
    );
  }

  Rect get boundingRect {
    final xs = textRegion.map((p) => p.x);
    final ys = textRegion.map((p) => p.y);

    return Rect.fromLTRB(
      xs.reduce((a, b) => a < b ? a : b),
      ys.reduce((a, b) => a < b ? a : b),
      xs.reduce((a, b) => a > b ? a : b),
      ys.reduce((a, b) => a > b ? a : b),
    );
  }
}
