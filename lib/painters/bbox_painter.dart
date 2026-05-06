import 'package:flutter/material.dart';

import '../models/ocr_item.dart';

const bboxOverlayColor = Color(0xFF2563EB);

class BBoxPainter extends CustomPainter {
  final List<OcrItem> items;
  final int? selectedIndex;
  final List<double> bbox;
  final bool isEditing;

  BBoxPainter({
    required this.items,
    this.selectedIndex,
    required this.bbox,
    this.isEditing = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final selected = selectedIndex;
    if (selected == null || selected < 0 || selected >= items.length) return;
    if (bbox.length < 4 || bbox[2] == 0 || bbox[3] == 0) return;

    final scaledRect = scaleSourceRect(
      items[selected].boundingRect,
      size,
      bbox,
    ).inflate(2);

    final fillPaint = Paint()
      ..isAntiAlias = true
      ..color = bboxOverlayColor.withValues(alpha: 0.14)
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..isAntiAlias = true
      ..color = bboxOverlayColor
      ..style = PaintingStyle.stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = isEditing ? 2 : 2.5;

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
        oldDelegate.bbox != bbox ||
        oldDelegate.isEditing != isEditing;
  }
}

Rect scaleSourceRect(Rect sourceRect, Size size, List<double> bbox) {
  final scaleX = size.width / (bbox[2]);
  final scaleY = size.height / (bbox[3]);
  return Rect.fromLTRB(
    sourceRect.left * scaleX,
    sourceRect.top * scaleY,
    sourceRect.right * scaleX,
    sourceRect.bottom * scaleY,
  );
}
