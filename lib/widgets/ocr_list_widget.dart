import 'package:flutter/material.dart';

import '../models/ocr_item.dart';

class OcrListWidget extends StatelessWidget {
  final List<OcrItem> items;
  final List<int> visibleIndexes;
  final int? selectedIndex;
  final int? editingIndex;
  final ValueChanged<int> onTap;
  final ValueChanged<int>? onEdit;
  final ValueChanged<int>? onSave;
  final ValueChanged<int>? onDelete;

  const OcrListWidget({
    super.key,
    required this.items,
    required this.visibleIndexes,
    required this.selectedIndex,
    this.editingIndex,
    required this.onTap,
    this.onEdit,
    this.onSave,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    if (visibleIndexes.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No OCR results match the current filters.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(8),
      itemCount: visibleIndexes.length,
      separatorBuilder: (_, index) => const SizedBox(height: 6),
      itemBuilder: (context, visibleIndex) {
        final originalIndex = visibleIndexes[visibleIndex];
        final item = items[originalIndex];
        final isSelected = selectedIndex == originalIndex;
        final isEditing = editingIndex == originalIndex;
        final rect = item.boundingRect;
        final confidence = (item.confidence * 100).toStringAsFixed(1);

        return Material(
          color: isSelected ? const Color(0xFFFFF1F1) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => onTap(originalIndex),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFFFFB3B3)
                      : const Color(0xFFE5EAF0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: const Color(0xFF111827),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (item.hasConfidence) ...[
                        _ConfidenceBadge(
                          confidence: item.confidence,
                          label: '$confidence%',
                        ),
                        const SizedBox(width: 6),
                      ],
                      IconButton.filledTonal(
                        tooltip: isEditing ? 'Save field' : 'Edit field',
                        onPressed: () {
                          if (isEditing) {
                            onSave?.call(originalIndex);
                          } else {
                            onEdit?.call(originalIndex);
                          }
                        },
                        icon: Icon(
                          isEditing ? Icons.check : Icons.edit_outlined,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.filledTonal(
                        tooltip: 'Delete field',
                        onPressed: () => onDelete?.call(originalIndex),
                        icon: const Icon(Icons.delete_outline, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'x ${rect.left.toStringAsFixed(0)}, y ${rect.top.toStringAsFixed(0)} - ${rect.width.toStringAsFixed(0)} x ${rect.height.toStringAsFixed(0)}',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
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

class _ConfidenceBadge extends StatelessWidget {
  final double confidence;
  final String label;

  const _ConfidenceBadge({required this.confidence, required this.label});

  @override
  Widget build(BuildContext context) {
    final Color color;
    if (confidence >= 0.9) {
      color = const Color(0xFF067647);
    } else if (confidence >= 0.7) {
      color = const Color(0xFFB54708);
    } else {
      color = const Color(0xFFB42318);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
