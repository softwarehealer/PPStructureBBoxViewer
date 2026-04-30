import 'package:flutter/material.dart';

import '../models/ocr_item.dart';

class BBoxPainter extends CustomPainter {
  final List<OcrItem> items;
  final int? selectedIndex;
  final List<double> bbox;

  BBoxPainter({required this.items, this.selectedIndex, required this.bbox});

  @override
  void paint(Canvas canvas, Size size) {
    final selected = selectedIndex;
    if (selected == null || selected < 0 || selected >= items.length) return;
    if (bbox.length < 4 || bbox[2] == 0 || bbox[3] == 0) return;

    final scaleX = size.width / bbox[2];
    final scaleY = size.height / (bbox[3]+00);
    final sourceRect = items[selected].boundingRect.inflate(4);
    final scaledRect = Rect.fromLTRB(
      sourceRect.left * scaleX,
      sourceRect.top * scaleY,
      sourceRect.right * scaleX,
      sourceRect.bottom * scaleY,
    );

    final fillPaint = Paint()
      ..isAntiAlias = true
      ..color = const Color(0xFFD92D20).withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..isAntiAlias = true
      ..color = const Color(0xFFD92D20)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    canvas.drawRRect(
      RRect.fromRectAndRadius(scaledRect, const Radius.circular(3)),
      fillPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(scaledRect, const Radius.circular(3)),
      strokePaint,
    );
  }

  @override
  bool shouldRepaint(covariant BBoxPainter oldDelegate) {
    return oldDelegate.items != items ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.bbox != bbox;
  }
}
