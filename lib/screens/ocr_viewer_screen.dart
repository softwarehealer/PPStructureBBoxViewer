import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/ocr_item.dart';
import '../models/ocr_page_result.dart';
import '../services/ocr_asset_loader.dart';
import '../widgets/image_with_boxes.dart';
import '../widgets/ocr_list_widget.dart';

const _viewerImageAssets = [
  'assets/viewer_images/proposal-page1.png',
  'assets/viewer_images/proposal-page2.png',
  'assets/viewer_images/proposal-page3.png',
  'assets/viewer_images/proposal-page4.png',
  'assets/viewer_images/proposal-page5.png',
];

const _viewerJsonAssets = [
  'assets/viewer_jsons/proposal_page1.json',
  'assets/viewer_jsons/proposal_page2.json',
  'assets/viewer_jsons/proposal-page3.json',
  'assets/viewer_jsons/proposal_page4.json',
  'assets/viewer_jsons/proposal_page5.json',
];

final List<_ViewerPageSpec> _viewerPages = _buildViewerPages(
  imageAssets: _viewerImageAssets,
  jsonAssets: _viewerJsonAssets,
);

enum ConfidenceFilter { all, high, medium, low }

extension ConfidenceFilterLabel on ConfidenceFilter {
  String get label {
    switch (this) {
      case ConfidenceFilter.all:
        return 'All';
      case ConfidenceFilter.high:
        return '>= 90%';
      case ConfidenceFilter.medium:
        return '70-89%';
      case ConfidenceFilter.low:
        return '< 70%';
    }
  }

  bool accepts(double confidence) {
    switch (this) {
      case ConfidenceFilter.all:
        return true;
      case ConfidenceFilter.high:
        return confidence >= 0.9;
      case ConfidenceFilter.medium:
        return confidence >= 0.7 && confidence < 0.9;
      case ConfidenceFilter.low:
        return confidence < 0.7;
    }
  }
}

class OcrViewerScreen extends StatefulWidget {
  const OcrViewerScreen({super.key});

  @override
  State<OcrViewerScreen> createState() => _OcrViewerScreenState();
}

class _OcrViewerScreenState extends State<OcrViewerScreen> {
  final TextEditingController _searchController = TextEditingController();

  OcrPageResult? data;
  int selectedPageIndex = 0;
  int? selectedIndex;
  String query = '';
  ConfidenceFilter confidenceFilter = ConfidenceFilter.all;
  bool isLoading = true;
  String? errorMessage;
  int _loadToken = 0;

  _ViewerPageSpec get selectedPage => _viewerPages[selectedPageIndex];

  @override
  void initState() {
    super.initState();
    loadJson();
  }

  @override
  void reassemble() {
    super.reassemble();
    loadJson(showLoading: false);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> loadJson({bool showLoading = true, int? pageIndex}) async {
    final targetIndex = pageIndex ?? selectedPageIndex;
    final pageSpec = _viewerPages[targetIndex];
    final token = ++_loadToken;

    if (showLoading) {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
    }

    try {
      final jsonString = await loadOcrJsonText(pageSpec.jsonAsset);
      final parsed = json.decode(jsonString) as Map<String, dynamic>;
      if (!mounted || token != _loadToken) return;
      setState(() {
        selectedPageIndex = targetIndex;
        data = OcrPageResult.fromJson(parsed);
        if (selectedIndex != null && selectedIndex! >= data!.res.length) {
          selectedIndex = null;
        }
        _clearSelectionIfHidden();
        isLoading = false;
        errorMessage = null;
      });
    } catch (error) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        selectedPageIndex = targetIndex;
        data = null;
        errorMessage = 'Unable to load ${pageSpec.jsonAsset}: $error';
        isLoading = false;
      });
    }
  }

  List<int> get _filteredIndexes {
    final page = data;
    if (page == null) return const [];

    final normalizedQuery = query.trim().toLowerCase();
    final indexes = <int>[];

    for (var index = 0; index < page.res.length; index++) {
      final item = page.res[index];
      final matchesText =
          normalizedQuery.isEmpty ||
          item.text.toLowerCase().contains(normalizedQuery);
      final matchesConfidence = confidenceFilter.accepts(item.confidence);

      if (matchesText && matchesConfidence) {
        indexes.add(index);
      }
    }

    return indexes;
  }

  void _selectPage(int index) {
    if (index == selectedPageIndex) return;
    setState(() {
      selectedPageIndex = index;
      selectedIndex = null;
      data = null;
    });
    loadJson(pageIndex: index);
  }

  void _setQuery(String value) {
    setState(() {
      query = value;
      _clearSelectionIfHidden();
    });
  }

  void _setConfidenceFilter(ConfidenceFilter filter) {
    setState(() {
      confidenceFilter = filter;
      _clearSelectionIfHidden();
    });
  }

  void _clearSelectionIfHidden() {
    final selected = selectedIndex;
    if (selected != null && !_filteredIndexes.contains(selected)) {
      selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final page = data;
    final filteredIndexes = _filteredIndexes;
    final selectedItem = selectedIndex == null || page == null
        ? null
        : page.res[selectedIndex!];

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      body: SafeArea(
        child: Column(
          children: [
            _Header(
              pageLabel: selectedPage.label,
              totalCount: page?.res.length ?? 0,
              visibleCount: filteredIndexes.length,
              selectedItem: selectedItem,
            ),
            _PageTabs(
              pages: _viewerPages,
              selectedIndex: selectedPageIndex,
              onSelected: _selectPage,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: _buildContent(theme, page, filteredIndexes),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(
    ThemeData theme,
    OcrPageResult? page,
    List<int> filteredIndexes,
  ) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (errorMessage != null || page == null) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 40,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'OCR data failed to load',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    errorMessage ?? 'No OCR data was found.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => loadJson(),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        SizedBox(
          width: 360,
          child: _InspectorPanel(
            controller: _searchController,
            query: query,
            filter: confidenceFilter,
            jsonAsset: selectedPage.jsonAsset,
            onQueryChanged: _setQuery,
            onFilterChanged: _setConfidenceFilter,
            child: OcrListWidget(
              items: page.res,
              visibleIndexes: filteredIndexes,
              selectedIndex: selectedIndex,
              onTap: (index) => setState(() => selectedIndex = index),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: ImageWithBoxes(
            key: ValueKey(selectedPage.imageAsset),
            imagePath: selectedPage.imageAsset,
            items: page.res,
            selectedIndex: selectedIndex,
            bbox: page.bbox,
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  final String pageLabel;
  final int totalCount;
  final int visibleCount;
  final OcrItem? selectedItem;

  const _Header({
    required this.pageLabel,
    required this.totalCount,
    required this.visibleCount,
    required this.selectedItem,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = selectedItem;

    return Container(
      height: 76,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE3E7EC))),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.document_scanner_outlined,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'OCR Box Viewer',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$pageLabel - $visibleCount visible of $totalCount OCR items',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.black54,
                  ),
                ),
              ],
            ),
          ),
          if (selected != null)
            Container(
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F1),
                border: Border.all(color: const Color(0xFFFFD1D1)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.gps_fixed,
                    color: Color(0xFFD92D20),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '${selected.text} - ${(selected.confidence * 100).toStringAsFixed(1)}%',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PageTabs extends StatelessWidget {
  final List<_ViewerPageSpec> pages;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const _PageTabs({
    required this.pages,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      alignment: Alignment.centerLeft,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: pages.length,
        separatorBuilder: (_, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final page = pages[index];
          final isSelected = selectedIndex == index;

          return Material(
            color: isSelected ? const Color(0xFF111827) : Colors.white,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onSelected(index),
              child: Container(
                constraints: const BoxConstraints(minWidth: 108),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF111827)
                        : const Color(0xFFD8DEE6),
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.image_outlined,
                      size: 18,
                      color: isSelected ? Colors.white : Colors.black54,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      page.label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isSelected ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _InspectorPanel extends StatelessWidget {
  final TextEditingController controller;
  final String query;
  final ConfidenceFilter filter;
  final String jsonAsset;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<ConfidenceFilter> onFilterChanged;
  final Widget child;

  const _InspectorPanel({
    required this.controller,
    required this.query,
    required this.filter,
    required this.jsonAsset,
    required this.onQueryChanged,
    required this.onFilterChanged,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE3E7EC)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'OCR results',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _assetName(jsonAsset),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.black54,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  onChanged: onQueryChanged,
                  decoration: InputDecoration(
                    hintText: 'Search text',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              controller.clear();
                              onQueryChanged('');
                            },
                            icon: const Icon(Icons.close),
                          ),
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFFF7F9FB),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFFD8DEE6)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFFD8DEE6)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ConfidenceFilter.values.map((value) {
                    return ChoiceChip(
                      label: Text(value.label),
                      selected: filter == value,
                      onSelected: (_) => onFilterChanged(value),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE3E7EC)),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _ViewerPageSpec {
  final String key;
  final String label;
  final String imageAsset;
  final String jsonAsset;

  const _ViewerPageSpec({
    required this.key,
    required this.label,
    required this.imageAsset,
    required this.jsonAsset,
  });
}

List<_ViewerPageSpec> _buildViewerPages({
  required List<String> imageAssets,
  required List<String> jsonAssets,
}) {
  final jsonByKey = {
    for (final jsonAsset in jsonAssets) _assetKey(jsonAsset): jsonAsset,
  };

  return imageAssets
      .map((imageAsset) {
        final key = _assetKey(imageAsset);
        final jsonAsset = jsonByKey[key];
        if (jsonAsset == null) {
          throw StateError('No OCR JSON asset found for $imageAsset');
        }

        return _ViewerPageSpec(
          key: key,
          label: _labelFromKey(key),
          imageAsset: imageAsset,
          jsonAsset: jsonAsset,
        );
      })
      .toList(growable: false);
}

String _assetKey(String path) {
  final fileName = _assetName(path);
  final dotIndex = fileName.lastIndexOf('.');
  final stem = dotIndex == -1 ? fileName : fileName.substring(0, dotIndex);
  return stem.replaceAll('_', '-').toLowerCase();
}

String _assetName(String path) {
  final slashIndex = path.lastIndexOf('/');
  return slashIndex == -1 ? path : path.substring(slashIndex + 1);
}

String _labelFromKey(String key) {
  final pageMatch = RegExp(r'page-?(\d+)$').firstMatch(key);
  if (pageMatch != null) {
    return 'Page ${pageMatch.group(1)}';
  }

  return key
      .split('-')
      .where((part) => part.isNotEmpty)
      .map((part) => part[0].toUpperCase() + part.substring(1))
      .join(' ');
}
