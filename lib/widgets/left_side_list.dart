import 'package:flutter/material.dart';
import '../models/ocr_item.dart';

class OcrListWidget extends StatelessWidget {
  final List<OcrItem> items;
  final int? selectedIndex;
  final Function(int) onTap;

  const OcrListWidget({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];

        return ListTile(
          title: Text(item.text),
          subtitle: Text(item.confidence.toStringAsFixed(2)),
          selected: selectedIndex == index,
          onTap: () => onTap(index),
        );
      },
    );
  }
}
