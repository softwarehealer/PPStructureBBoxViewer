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

  void _resetZoom() {
    _controller.value = Matrix4.identity();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final aspectRatio = widget.bbox.length >= 4 && widget.bbox[3] != 0
        ? widget.bbox[2] / widget.bbox[3]
        : 1.0;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFE9EDF2),
        border: Border.all(color: const Color(0xFFD8DEE6)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                transformationController: _controller,
                minScale: 1,
                maxScale: 5,
                boundaryMargin: const EdgeInsets.all(double.infinity),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: AspectRatio(
                      aspectRatio: aspectRatio,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: const Color(0xFFC9D2DD)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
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
                  ),
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: const Color(0xFFD8DEE6)),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: IconButton(
                  tooltip: 'Reset zoom',
                  onPressed: _resetZoom,
                  icon: const Icon(Icons.center_focus_strong),
                ),
              ),
            ),
            if (widget.selectedIndex == null)
              const Positioned(left: 16, bottom: 16, child: _HintPill()),
          ],
        ),
      ),
    );
  }
}

class _HintPill extends StatelessWidget {
  const _HintPill();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFD8DEE6)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text('Select an OCR result to show its bounding box'),
      ),
    );
  }
}
