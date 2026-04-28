import 'package:flutter/material.dart';
import '../models/ocr_item.dart';
import '../painters/bbox_painter.dart';

class ImageWithBoxes extends StatefulWidget {
  final String imagePath;
  final List<OcrItem> items;
  final int? selectedIndex;
  final List<double> bbox;

  const ImageWithBoxes({
    super.key,
    required this.imagePath,
    required this.items,
    required this.selectedIndex,
    required this.bbox,
  });

  @override
  State<ImageWithBoxes> createState() => _ImageWithBoxesState();
}

class _ImageWithBoxesState extends State<ImageWithBoxes> {
  final TransformationController _controller = TransformationController();

  @override
  void dispose() {
    _controller.dispose(); // 👈 important
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return InteractiveViewer(
          transformationController: _controller,
          minScale: 1,
          maxScale: 5,
          boundaryMargin: const EdgeInsets.all(double.infinity),
          child: Center(
            child: AspectRatio(
              aspectRatio: widget.bbox[2] / widget.bbox[3], // 👈 dynamic
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Image.asset(
                      widget.imagePath,
                      fit: BoxFit.fill,
                    ),
                  ),
                  Positioned.fill(
                    child: CustomPaint(
                      painter: BBoxPainter(
                        items: widget.items,
                        selectedIndex: widget.selectedIndex,
                        bbox: widget.bbox,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}