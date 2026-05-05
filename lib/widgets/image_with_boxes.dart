import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/ocr_item.dart';
import '../models/point.dart' as ocr;
import '../painters/bbox_painter.dart';

class ImageWithBoxes extends StatefulWidget {
  final String imagePath;
  final Uint8List? imageBytes;
  final List<OcrItem> items;
  final int? selectedIndex;
  final List<double> bbox;
  final bool isEditing;
  final ValueChanged<List<ocr.Point>>? onTextRegionChanged;

  const ImageWithBoxes({
    super.key,
    required this.imagePath,
    this.imageBytes,
    required this.items,
    required this.selectedIndex,
    required this.bbox,
    this.isEditing = false,
    this.onTextRegionChanged,
  });

  @override
  State<ImageWithBoxes> createState() => _ImageWithBoxesState();
}

class PdfImagePage {
  final String imagePath;
  final Uint8List? imageBytes;
  final List<OcrItem> items;
  final List<double> bbox;

  const PdfImagePage({
    required this.imagePath,
    this.imageBytes,
    required this.items,
    required this.bbox,
  });
}

class PdfStackViewer extends StatefulWidget {
  final List<PdfImagePage> pages;
  final int selectedPageIndex;
  final int? selectedItemIndex;
  final bool isEditing;
  final ValueChanged<int> onPageSelected;
  final ValueChanged<List<ocr.Point>>? onTextRegionChanged;

  const PdfStackViewer({
    super.key,
    required this.pages,
    required this.selectedPageIndex,
    required this.selectedItemIndex,
    required this.isEditing,
    required this.onPageSelected,
    this.onTextRegionChanged,
  });

  @override
  State<PdfStackViewer> createState() => _PdfStackViewerState();
}

class _PdfStackViewerState extends State<PdfStackViewer> {
  final TransformationController _controller = TransformationController();
  final ScrollController _scrollController = ScrollController();
  final List<GlobalKey> _pageKeys = [];

  _DragMode? _dragMode;
  Rect? _dragStartRect;
  Offset? _dragStartPosition;
  Size? _dragSurfaceSize;
  int? _dragPageIndex;
  List<ocr.Point>? _previewTextRegion;

  bool get _canEdit {
    final selectedPage = widget.selectedPageIndex;
    final selectedItem = widget.selectedItemIndex;
    return widget.isEditing &&
        widget.onTextRegionChanged != null &&
        selectedPage >= 0 &&
        selectedPage < widget.pages.length &&
        selectedItem != null &&
        selectedItem >= 0 &&
        selectedItem < widget.pages[selectedPage].items.length &&
        _hasValidPageBox(widget.pages[selectedPage].bbox);
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant PdfStackViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPageKeys();
    if (oldWidget.selectedPageIndex != widget.selectedPageIndex ||
        oldWidget.selectedItemIndex != widget.selectedItemIndex ||
        oldWidget.isEditing != widget.isEditing) {
      _previewTextRegion = null;
    }
    if (oldWidget.selectedPageIndex != widget.selectedPageIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollSelectedPageIntoView();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    _syncPageKeys();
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
              child: Listener(
                onPointerSignal: _handlePointerSignal,
                child: InteractiveViewer(
                  transformationController: _controller,
                  minScale: 0.75,
                  maxScale: 5,
                  scaleEnabled: false,
                  panEnabled: false,
                  boundaryMargin: const EdgeInsets.all(double.infinity),
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 840),
                        child: Column(
                          children: [
                            for (
                              var index = 0;
                              index < widget.pages.length;
                              index++
                            )
                              Padding(
                                key: _pageKeys[index],
                                padding: EdgeInsets.only(
                                  bottom: index == widget.pages.length - 1
                                      ? 0
                                      : 24,
                                ),
                                child: _buildPage(index),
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
                  onPressed: () => _controller.value = Matrix4.identity(),
                  icon: const Icon(Icons.center_focus_strong),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPage(int index) {
    final page = widget.pages[index];
    final isSelectedPage = widget.selectedPageIndex == index;
    final canEditPage = _canEdit && isSelectedPage;
    final pageItems = List<OcrItem>.of(page.items);
    if (canEditPage &&
        widget.selectedItemIndex != null &&
        _previewTextRegion != null) {
      pageItems[widget.selectedItemIndex!] =
          pageItems[widget.selectedItemIndex!].copyWith(
            textRegion: _previewTextRegion,
          );
    }
    final aspectRatio = page.bbox.length >= 4 && page.bbox[3] != 0
        ? page.bbox[2] / page.bbox[3]
        : 1.0;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isSelectedPage ? const Color(0xFFFFF1F1) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: AspectRatio(
          aspectRatio: aspectRatio,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(
                color: isSelectedPage
                    ? bboxOverlayColor
                    : const Color(0xFFC9D2DD),
                width: isSelectedPage ? 2 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final surfaceSize = constraints.biggest;
                return Stack(
                  children: [
                    Positioned.fill(
                      child: _ViewerImage(
                        path: page.imagePath,
                        bytes: page.imageBytes,
                      ),
                    ),
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => widget.onPageSelected(index),
                        onPanStart: canEditPage
                            ? (details) => _startDrag(
                                pageIndex: index,
                                localPosition: details.localPosition,
                                surfaceSize: surfaceSize,
                              )
                            : null,
                        onPanUpdate: canEditPage
                            ? (details) => _updateDrag(details.localPosition)
                            : null,
                        onPanEnd: canEditPage ? (_) => _endDrag() : null,
                        onPanCancel: canEditPage ? _endDrag : null,
                      ),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: BBoxPainter(
                            items: pageItems,
                            selectedIndex: isSelectedPage
                                ? widget.selectedItemIndex
                                : null,
                            bbox: page.bbox,
                            isEditing: canEditPage,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  bool _hasValidPageBox(List<double> bbox) {
    return bbox.length >= 4 && bbox[2] > 0 && bbox[3] > 0;
  }

  void _syncPageKeys() {
    while (_pageKeys.length < widget.pages.length) {
      _pageKeys.add(GlobalKey());
    }
    if (_pageKeys.length > widget.pages.length) {
      _pageKeys.removeRange(widget.pages.length, _pageKeys.length);
    }
  }

  void _scrollSelectedPageIntoView() {
    final index = widget.selectedPageIndex;
    if (index < 0 || index >= _pageKeys.length) return;
    final context = _pageKeys[index].currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: 0.08,
    );
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final isControlPressed =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (!isControlPressed) return;

    GestureBinding.instance.pointerSignalResolver.register(event, (
      resolvedEvent,
    ) {
      if (resolvedEvent is! PointerScrollEvent) return;
      final scaleDelta = resolvedEvent.scrollDelta.dy < 0 ? 1.08 : 0.92;
      _zoomAt(resolvedEvent.localPosition, scaleDelta);
    });
  }

  void _zoomAt(Offset focalPoint, double scaleDelta) {
    final currentScale = _controller.value.getMaxScaleOnAxis();
    final targetScale = (currentScale * scaleDelta).clamp(0.75, 5.0);
    final effectiveDelta = targetScale / currentScale;
    final zoom = Matrix4.identity()
      ..translateByDouble(focalPoint.dx, focalPoint.dy, 0, 1)
      ..scaleByDouble(effectiveDelta, effectiveDelta, effectiveDelta, 1)
      ..translateByDouble(-focalPoint.dx, -focalPoint.dy, 0, 1);
    _controller.value = zoom.multiplied(_controller.value);
  }

  void _startDrag({
    required int pageIndex,
    required Offset localPosition,
    required Size surfaceSize,
  }) {
    final selected = widget.selectedItemIndex;
    if (selected == null || pageIndex < 0 || pageIndex >= widget.pages.length) {
      return;
    }
    final page = widget.pages[pageIndex];
    if (selected < 0 || selected >= page.items.length) return;

    final rect = scaleSourceRect(
      page.items[selected].boundingRect,
      surfaceSize,
      page.bbox,
    );
    _dragMode = _resolveDragMode(localPosition, rect);
    _dragStartRect = rect;
    _dragStartPosition = localPosition;
    _dragSurfaceSize = surfaceSize;
    _dragPageIndex = pageIndex;
  }

  void _updateDrag(Offset localPosition) {
    final mode = _dragMode;
    final startRect = _dragStartRect;
    final startPosition = _dragStartPosition;
    final surfaceSize = _dragSurfaceSize;
    final pageIndex = _dragPageIndex;
    if (mode == null ||
        startRect == null ||
        startPosition == null ||
        surfaceSize == null ||
        pageIndex == null) {
      return;
    }
    if (surfaceSize.width == 0 || surfaceSize.height == 0) return;

    final editedRect = _normalizeAndClampRect(
      _applyDrag(startRect, localPosition - startPosition, mode),
      surfaceSize,
    );
    setState(() {
      _previewTextRegion = _screenRectToTextRegion(
        editedRect,
        surfaceSize,
        widget.pages[pageIndex].bbox,
      );
    });
  }

  void _endDrag() {
    if (_previewTextRegion != null) {
      widget.onTextRegionChanged?.call(_previewTextRegion!);
    }
    _dragMode = null;
    _dragStartRect = null;
    _dragStartPosition = null;
    _dragSurfaceSize = null;
    _dragPageIndex = null;
  }
}

class _ImageWithBoxesState extends State<ImageWithBoxes> {
  final TransformationController _controller = TransformationController();

  _DragMode? _dragMode;
  Rect? _dragStartRect;
  Offset? _dragStartPosition;
  Size? _dragSurfaceSize;
  List<ocr.Point>? _previewTextRegion;

  void _resetZoom() {
    _controller.value = Matrix4.identity();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ImageWithBoxes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex ||
        oldWidget.isEditing != widget.isEditing ||
        oldWidget.items != widget.items) {
      _previewTextRegion = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final aspectRatio = widget.bbox.length >= 4 && widget.bbox[3] != 0
        ? widget.bbox[2] / widget.bbox[3]
        : 1.0;
    final canEdit =
        widget.isEditing &&
        widget.selectedIndex != null &&
        widget.onTextRegionChanged != null &&
        _hasValidPageBox;
    final visibleItems = List<OcrItem>.of(widget.items);
    if (canEdit && _previewTextRegion != null) {
      visibleItems[widget.selectedIndex!] = visibleItems[widget.selectedIndex!]
          .copyWith(textRegion: _previewTextRegion);
    }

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
                panEnabled: !canEdit,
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
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final surfaceSize = constraints.biggest;
                            return Stack(
                              children: [
                                Positioned.fill(
                                  child: _ViewerImage(
                                    path: widget.imagePath,
                                    bytes: widget.imageBytes,
                                  ),
                                ),
                                if (canEdit)
                                  Positioned.fill(
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onPanStart: (details) => _startDrag(
                                        details.localPosition,
                                        surfaceSize,
                                      ),
                                      onPanUpdate: (details) =>
                                          _updateDrag(details.localPosition),
                                      onPanEnd: (_) => _endDrag(),
                                      onPanCancel: _endDrag,
                                    ),
                                  ),
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: CustomPaint(
                                      painter: BBoxPainter(
                                        items: visibleItems,
                                        selectedIndex: widget.selectedIndex,
                                        bbox: widget.bbox,
                                        isEditing: canEdit,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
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

  bool get _hasValidPageBox {
    return widget.bbox.length >= 4 && widget.bbox[2] > 0 && widget.bbox[3] > 0;
  }

  void _startDrag(Offset localPosition, Size surfaceSize) {
    final selected = widget.selectedIndex;
    if (selected == null || selected < 0 || selected >= widget.items.length) {
      return;
    }

    final rect = scaleSourceRect(
      widget.items[selected].boundingRect,
      surfaceSize,
      widget.bbox,
    );
    _dragMode = _resolveDragMode(localPosition, rect);
    _dragStartRect = rect;
    _dragStartPosition = localPosition;
    _dragSurfaceSize = surfaceSize;
  }

  void _updateDrag(Offset localPosition) {
    final mode = _dragMode;
    final startRect = _dragStartRect;
    final startPosition = _dragStartPosition;
    final surfaceSize = _dragSurfaceSize;
    if (mode == null || startRect == null || startPosition == null) return;
    if (surfaceSize == null ||
        surfaceSize.width == 0 ||
        surfaceSize.height == 0) {
      return;
    }

    final delta = localPosition - startPosition;
    Rect editedRect;
    switch (mode) {
      case _DragMode.move:
        editedRect = startRect.shift(delta);
        break;
      case _DragMode.topLeft:
        editedRect = Rect.fromLTRB(
          startRect.left + delta.dx,
          startRect.top + delta.dy,
          startRect.right,
          startRect.bottom,
        );
        break;
      case _DragMode.topRight:
        editedRect = Rect.fromLTRB(
          startRect.left,
          startRect.top + delta.dy,
          startRect.right + delta.dx,
          startRect.bottom,
        );
        break;
      case _DragMode.bottomRight:
        editedRect = Rect.fromLTRB(
          startRect.left,
          startRect.top,
          startRect.right + delta.dx,
          startRect.bottom + delta.dy,
        );
        break;
      case _DragMode.bottomLeft:
        editedRect = Rect.fromLTRB(
          startRect.left + delta.dx,
          startRect.top,
          startRect.right,
          startRect.bottom + delta.dy,
        );
        break;
      case _DragMode.left:
        editedRect = Rect.fromLTRB(
          startRect.left + delta.dx,
          startRect.top,
          startRect.right,
          startRect.bottom,
        );
        break;
      case _DragMode.top:
        editedRect = Rect.fromLTRB(
          startRect.left,
          startRect.top + delta.dy,
          startRect.right,
          startRect.bottom,
        );
        break;
      case _DragMode.right:
        editedRect = Rect.fromLTRB(
          startRect.left,
          startRect.top,
          startRect.right + delta.dx,
          startRect.bottom,
        );
        break;
      case _DragMode.bottom:
        editedRect = Rect.fromLTRB(
          startRect.left,
          startRect.top,
          startRect.right,
          startRect.bottom + delta.dy,
        );
        break;
    }

    editedRect = _normalizeAndClampRect(editedRect, surfaceSize);
    setState(() {
      _previewTextRegion = _screenRectToTextRegion(editedRect, surfaceSize);
    });
  }

  void _endDrag() {
    if (_previewTextRegion != null) {
      widget.onTextRegionChanged?.call(_previewTextRegion!);
    }
    _dragMode = null;
    _dragStartRect = null;
    _dragStartPosition = null;
    _dragSurfaceSize = null;
  }

  _DragMode? _resolveDragMode(Offset position, Rect rect) {
    const handleHitSize = 18.0;
    final handles = <_DragMode, Offset>{
      _DragMode.topLeft: rect.topLeft,
      _DragMode.topRight: rect.topRight,
      _DragMode.bottomRight: rect.bottomRight,
      _DragMode.bottomLeft: rect.bottomLeft,
    };

    for (final entry in handles.entries) {
      if ((position - entry.value).distance <= handleHitSize) {
        return entry.key;
      }
    }

    const edgeHitSize = 14.0;
    if (position.dx >= rect.left - edgeHitSize &&
        position.dx <= rect.right + edgeHitSize) {
      if ((position.dy - rect.top).abs() <= edgeHitSize) {
        return _DragMode.top;
      }
      if ((position.dy - rect.bottom).abs() <= edgeHitSize) {
        return _DragMode.bottom;
      }
    }
    if (position.dy >= rect.top - edgeHitSize &&
        position.dy <= rect.bottom + edgeHitSize) {
      if ((position.dx - rect.left).abs() <= edgeHitSize) {
        return _DragMode.left;
      }
      if ((position.dx - rect.right).abs() <= edgeHitSize) {
        return _DragMode.right;
      }
    }

    if (rect.inflate(8).contains(position)) {
      return _DragMode.move;
    }

    return null;
  }

  Rect _normalizeAndClampRect(Rect rect, Size surfaceSize) {
    const minSize = 4.0;
    final normalized = Rect.fromLTRB(
      rect.left < rect.right ? rect.left : rect.right,
      rect.top < rect.bottom ? rect.top : rect.bottom,
      rect.left < rect.right ? rect.right : rect.left,
      rect.top < rect.bottom ? rect.bottom : rect.top,
    );

    var left = normalized.left.clamp(0.0, surfaceSize.width);
    var top = normalized.top.clamp(0.0, surfaceSize.height);
    var right = normalized.right.clamp(0.0, surfaceSize.width);
    var bottom = normalized.bottom.clamp(0.0, surfaceSize.height);

    if (right - left < minSize) {
      right = (left + minSize).clamp(0.0, surfaceSize.width);
      left = (right - minSize).clamp(0.0, surfaceSize.width);
    }
    if (bottom - top < minSize) {
      bottom = (top + minSize).clamp(0.0, surfaceSize.height);
      top = (bottom - minSize).clamp(0.0, surfaceSize.height);
    }

    return Rect.fromLTRB(left, top, right, bottom);
  }

  List<ocr.Point> _screenRectToTextRegion(Rect rect, Size surfaceSize) {
    final scaleX = widget.bbox[2] / surfaceSize.width;
    final scaleY = widget.bbox[3] / surfaceSize.height;
    final left = rect.left * scaleX;
    final top = rect.top * scaleY;
    final right = rect.right * scaleX;
    final bottom = rect.bottom * scaleY;

    return [
      ocr.Point(left, top),
      ocr.Point(right, top),
      ocr.Point(right, bottom),
      ocr.Point(left, bottom),
    ];
  }
}

enum _DragMode {
  move,
  topLeft,
  topRight,
  bottomRight,
  bottomLeft,
  left,
  top,
  right,
  bottom,
}

Rect _applyDrag(Rect startRect, Offset delta, _DragMode mode) {
  switch (mode) {
    case _DragMode.move:
      return startRect.shift(delta);
    case _DragMode.topLeft:
      return Rect.fromLTRB(
        startRect.left + delta.dx,
        startRect.top + delta.dy,
        startRect.right,
        startRect.bottom,
      );
    case _DragMode.topRight:
      return Rect.fromLTRB(
        startRect.left,
        startRect.top + delta.dy,
        startRect.right + delta.dx,
        startRect.bottom,
      );
    case _DragMode.bottomRight:
      return Rect.fromLTRB(
        startRect.left,
        startRect.top,
        startRect.right + delta.dx,
        startRect.bottom + delta.dy,
      );
    case _DragMode.bottomLeft:
      return Rect.fromLTRB(
        startRect.left + delta.dx,
        startRect.top,
        startRect.right,
        startRect.bottom + delta.dy,
      );
    case _DragMode.left:
      return Rect.fromLTRB(
        startRect.left + delta.dx,
        startRect.top,
        startRect.right,
        startRect.bottom,
      );
    case _DragMode.top:
      return Rect.fromLTRB(
        startRect.left,
        startRect.top + delta.dy,
        startRect.right,
        startRect.bottom,
      );
    case _DragMode.right:
      return Rect.fromLTRB(
        startRect.left,
        startRect.top,
        startRect.right + delta.dx,
        startRect.bottom,
      );
    case _DragMode.bottom:
      return Rect.fromLTRB(
        startRect.left,
        startRect.top,
        startRect.right,
        startRect.bottom + delta.dy,
      );
  }
}

_DragMode? _resolveDragMode(Offset position, Rect rect) {
  const handleHitSize = 18.0;
  final handles = <_DragMode, Offset>{
    _DragMode.topLeft: rect.topLeft,
    _DragMode.topRight: rect.topRight,
    _DragMode.bottomRight: rect.bottomRight,
    _DragMode.bottomLeft: rect.bottomLeft,
  };

  for (final entry in handles.entries) {
    if ((position - entry.value).distance <= handleHitSize) {
      return entry.key;
    }
  }

  const edgeHitSize = 14.0;
  if (position.dx >= rect.left - edgeHitSize &&
      position.dx <= rect.right + edgeHitSize) {
    if ((position.dy - rect.top).abs() <= edgeHitSize) {
      return _DragMode.top;
    }
    if ((position.dy - rect.bottom).abs() <= edgeHitSize) {
      return _DragMode.bottom;
    }
  }
  if (position.dy >= rect.top - edgeHitSize &&
      position.dy <= rect.bottom + edgeHitSize) {
    if ((position.dx - rect.left).abs() <= edgeHitSize) {
      return _DragMode.left;
    }
    if ((position.dx - rect.right).abs() <= edgeHitSize) {
      return _DragMode.right;
    }
  }

  if (rect.inflate(8).contains(position)) {
    return _DragMode.move;
  }

  return null;
}

Rect _normalizeAndClampRect(Rect rect, Size surfaceSize) {
  const minSize = 4.0;
  final normalized = Rect.fromLTRB(
    rect.left < rect.right ? rect.left : rect.right,
    rect.top < rect.bottom ? rect.top : rect.bottom,
    rect.left < rect.right ? rect.right : rect.left,
    rect.top < rect.bottom ? rect.bottom : rect.top,
  );

  var left = normalized.left.clamp(0.0, surfaceSize.width);
  var top = normalized.top.clamp(0.0, surfaceSize.height);
  var right = normalized.right.clamp(0.0, surfaceSize.width);
  var bottom = normalized.bottom.clamp(0.0, surfaceSize.height);

  if (right - left < minSize) {
    right = (left + minSize).clamp(0.0, surfaceSize.width);
    left = (right - minSize).clamp(0.0, surfaceSize.width);
  }
  if (bottom - top < minSize) {
    bottom = (top + minSize).clamp(0.0, surfaceSize.height);
    top = (bottom - minSize).clamp(0.0, surfaceSize.height);
  }

  return Rect.fromLTRB(left, top, right, bottom);
}

List<ocr.Point> _screenRectToTextRegion(
  Rect rect,
  Size surfaceSize,
  List<double> bbox,
) {
  final scaleX = bbox[2] / surfaceSize.width;
  final scaleY = bbox[3] / surfaceSize.height;
  final left = rect.left * scaleX;
  final top = rect.top * scaleY;
  final right = rect.right * scaleX;
  final bottom = rect.bottom * scaleY;

  return [
    ocr.Point(left, top),
    ocr.Point(right, top),
    ocr.Point(right, bottom),
    ocr.Point(left, bottom),
  ];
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

class _ViewerImage extends StatelessWidget {
  final String path;
  final Uint8List? bytes;

  const _ViewerImage({required this.path, this.bytes});

  @override
  Widget build(BuildContext context) {
    if (bytes != null) {
      return Image.memory(bytes!, fit: BoxFit.fill);
    }
    if (path.startsWith('assets/')) {
      return Image.asset(path, fit: BoxFit.fill);
    }
    return const ColoredBox(color: Color(0xFFE5EAF0));
  }
}
