import 'package:flutter/material.dart';

import 'point.dart';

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

  OcrItem copyWith({
    String? text,
    double? confidence,
    List<Point>? textRegion,
  }) {
    return OcrItem(
      text: text ?? this.text,
      confidence: confidence ?? this.confidence,
      textRegion: textRegion ?? this.textRegion,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'text': text,
      'confidence': confidence,
      'text_region': textRegion.map((point) => point.toJson()).toList(),
    };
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
