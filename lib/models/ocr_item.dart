import 'package:flutter/material.dart';

import 'point.dart';

class OcrItem {
  final String text;
  final double confidence;
  final bool hasConfidence;
  final List<Point> textRegion;
  final List<Object>? sourcePath;
  final String? sourceBoxFormat;
  final List<Object>? sourceTextPath;

  OcrItem({
    required this.text,
    required this.confidence,
    this.hasConfidence = true,
    required this.textRegion,
    this.sourcePath,
    this.sourceBoxFormat,
    this.sourceTextPath,
  });

  factory OcrItem.fromJson(Map<String, dynamic> json) {
    return OcrItem(
      text: json['text'],
      confidence: json['confidence'] == null
          ? 1
          : (json['confidence'] as num).toDouble(),
      hasConfidence: json['confidence'] != null,
      textRegion: (json['text_region'] as List)
          .map((e) => Point.fromJson(e))
          .toList(),
    );
  }

  OcrItem copyWith({
    String? text,
    double? confidence,
    bool? hasConfidence,
    List<Point>? textRegion,
    List<Object>? sourcePath,
    String? sourceBoxFormat,
    List<Object>? sourceTextPath,
  }) {
    return OcrItem(
      text: text ?? this.text,
      confidence: confidence ?? this.confidence,
      hasConfidence: hasConfidence ?? this.hasConfidence,
      textRegion: textRegion ?? this.textRegion,
      sourcePath: sourcePath ?? this.sourcePath,
      sourceBoxFormat: sourceBoxFormat ?? this.sourceBoxFormat,
      sourceTextPath: sourceTextPath ?? this.sourceTextPath,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'text': text,
      if (hasConfidence) 'confidence': confidence,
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
