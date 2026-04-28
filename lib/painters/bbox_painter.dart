import 'package:flutter/material.dart';
import '../models/ocr_item.dart';

class BBoxPainter extends CustomPainter {
  final List<OcrItem> items;
  final int? selectedIndex;
  final List<double> bbox;

  BBoxPainter({required this.items, this.selectedIndex, required this.bbox});

  @override
  void paint(Canvas canvas, Size size) {
    // 👉 If nothing selected → draw nothing
    if (selectedIndex == null) return;

    final scaleX = size.width / (bbox[2]+10);
    final scaleY = size.height / bbox[3];

    final paint = Paint()
      ..color = Colors.red
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    final item = items[selectedIndex!];

    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = 0;
    double maxY = 0;

    for (final p in item.textRegion) {
      if (p.x < minX) minX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.x > maxX) maxX = p.x;
      if (p.y > maxY) maxY = p.y;
    }

    const double padX = 4; // horizontal padding
    const double padY = 4; // vertical padding

    final left = (minX * scaleX) - padX;
    final top = (minY * scaleY) - padY;
    final width = ((maxX - minX) * scaleX) + (padX * .5);
    final height = ((maxY - minY) * scaleY) + (padY * .5);

    canvas.drawRect(Rect.fromLTWH(left, top, width, height), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
