import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/ocr_item.dart';
import '../models/ocr_page_result.dart';
import '../models/point.dart' as ocr;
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

enum ViewerMode { images, pdf }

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
  final List<OcrPageResult?> pageData = List<OcrPageResult?>.filled(
    _viewerPages.length,
    null,
  );
  int selectedPageIndex = 0;
  int? selectedIndex;
  int? editingIndex;
  List<ocr.Point>? draftTextRegion;
  String? draftText;
  String query = '';
  ConfidenceFilter confidenceFilter = ConfidenceFilter.all;
  ViewerMode viewerMode = ViewerMode.images;
  bool isLoading = true;
  bool isPdfLoading = false;
  String? errorMessage;
  String? pdfErrorMessage;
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
      final loadedPage = OcrPageResult.fromJson(parsed);
      setState(() {
        selectedPageIndex = targetIndex;
        data = loadedPage;
        pageData[targetIndex] = loadedPage;
        editingIndex = null;
        draftTextRegion = null;
        draftText = null;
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

  List<_PdfFieldEntry> get _filteredPdfEntries {
    final normalizedQuery = query.trim().toLowerCase();
    final entries = <_PdfFieldEntry>[];

    for (var pageIndex = 0; pageIndex < pageData.length; pageIndex++) {
      final page = pageData[pageIndex];
      if (page == null) continue;

      for (var itemIndex = 0; itemIndex < page.res.length; itemIndex++) {
        var item = page.res[itemIndex];
        if (pageIndex == selectedPageIndex &&
            itemIndex == editingIndex &&
            draftTextRegion != null) {
          item = item.copyWith(text: draftText, textRegion: draftTextRegion);
        }

        final matchesText =
            normalizedQuery.isEmpty ||
            item.text.toLowerCase().contains(normalizedQuery);
        final matchesConfidence = confidenceFilter.accepts(item.confidence);
        if (!matchesText || !matchesConfidence) continue;

        entries.add(
          _PdfFieldEntry(
            pageIndex: pageIndex,
            itemIndex: itemIndex,
            item: item,
            pageLabel: _viewerPages[pageIndex].label,
          ),
        );
      }
    }

    return entries;
  }

  void _selectPage(int index) {
    if (index == selectedPageIndex) return;
    setState(() {
      selectedPageIndex = index;
      selectedIndex = null;
      editingIndex = null;
      draftTextRegion = null;
      draftText = null;
      data = pageData[index];
      isLoading = data == null;
    });
    if (pageData[index] == null) {
      loadJson(pageIndex: index);
    }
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

  void _selectItem(int index) {
    setState(() {
      selectedIndex = index;
      if (editingIndex != index) {
        editingIndex = null;
        draftTextRegion = null;
        draftText = null;
      }
    });
  }

  void _selectPdfItem(_PdfFieldEntry entry) {
    final keepDraft =
        selectedPageIndex == entry.pageIndex && editingIndex == entry.itemIndex;
    setState(() {
      selectedPageIndex = entry.pageIndex;
      data = pageData[entry.pageIndex];
      selectedIndex = entry.itemIndex;
      if (!keepDraft) {
        editingIndex = null;
        draftTextRegion = null;
        draftText = null;
      }
      isLoading = data == null;
    });
  }

  void _startEditingSelected() {
    final selected = selectedIndex;
    if (selected == null) return;
    _startEditingItem(selected);
  }

  void _startEditingItem(int index) {
    final page = data;
    if (page == null) return;
    if (index < 0 || index >= page.res.length) return;

    setState(() {
      selectedIndex = index;
      editingIndex = index;
      draftTextRegion = List<ocr.Point>.of(page.res[index].textRegion);
      draftText = page.res[index].text;
    });
  }

  void _startEditingPdfItem(_PdfFieldEntry entry) {
    setState(() {
      selectedPageIndex = entry.pageIndex;
      data = pageData[entry.pageIndex];
      selectedIndex = entry.itemIndex;
    });
    _startEditingItem(entry.itemIndex);
  }

  void _updateDraftTextRegion(List<ocr.Point> textRegion) {
    if (editingIndex == null) return;
    setState(() {
      draftTextRegion = textRegion;
    });
  }

  void _updateDraftRect(Rect rect) {
    _updateDraftTextRegion(_rectToTextRegion(rect));
  }

  void _updateDraftText(String text) {
    if (editingIndex == null) return;
    setState(() {
      draftText = text;
    });
  }

  void _saveEditingSelected() {
    final page = data;
    final selected = editingIndex;
    final draft = draftTextRegion;
    if (page == null || selected == null) return;
    if (selected < 0 || selected >= page.res.length) return;
    if (draft == null) return;

    final updatedItems = List<OcrItem>.of(page.res);
    updatedItems[selected] = updatedItems[selected].copyWith(
      text: draftText ?? updatedItems[selected].text,
      textRegion: draft,
    );
    final updatedPage = page.copyWith(res: updatedItems);

    setState(() {
      data = updatedPage;
      pageData[selectedPageIndex] = updatedPage;
      selectedIndex = selected;
      editingIndex = null;
      draftTextRegion = null;
      draftText = null;
    });
  }

  void _saveEditingItem(int index) {
    if (editingIndex != index) {
      _selectItem(index);
      return;
    }
    _saveEditingSelected();
  }

  void _saveEditingPdfItem(_PdfFieldEntry entry) {
    if (selectedPageIndex != entry.pageIndex ||
        editingIndex != entry.itemIndex) {
      _selectPdfItem(entry);
      return;
    }
    _saveEditingSelected();
  }

  Future<void> _copyCurrentJson() async {
    final page = data;
    if (page == null) return;

    const encoder = JsonEncoder.withIndent('  ');
    await Clipboard.setData(
      ClipboardData(text: encoder.convert(page.toJson())),
    );
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${selectedPage.label} JSON copied')),
    );
  }

  Future<void> _setViewerMode(ViewerMode mode) async {
    if (viewerMode == mode) return;

    setState(() {
      viewerMode = mode;
      editingIndex = null;
      draftTextRegion = null;
      draftText = null;
    });

    if (mode == ViewerMode.pdf) {
      await _ensurePdfPagesLoaded();
    }
  }

  Future<void> _ensurePdfPagesLoaded() async {
    if (pageData.every((page) => page != null)) return;

    setState(() {
      isPdfLoading = true;
      pdfErrorMessage = null;
    });

    try {
      for (var index = 0; index < _viewerPages.length; index++) {
        if (pageData[index] != null) continue;
        final jsonString = await loadOcrJsonText(_viewerPages[index].jsonAsset);
        final parsed = json.decode(jsonString) as Map<String, dynamic>;
        pageData[index] = OcrPageResult.fromJson(parsed);
      }
      if (!mounted) return;
      setState(() {
        data = pageData[selectedPageIndex];
        isLoading = data == null;
        isPdfLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        pdfErrorMessage = 'Unable to load PDF mode pages: $error';
        isPdfLoading = false;
      });
    }
  }

  void _clearSelectionIfHidden() {
    final selected = selectedIndex;
    final isHidden = viewerMode == ViewerMode.pdf
        ? selected != null &&
              !_filteredPdfEntries.any(
                (entry) =>
                    entry.pageIndex == selectedPageIndex &&
                    entry.itemIndex == selected,
              )
        : selected != null && !_filteredIndexes.contains(selected);

    if (isHidden) {
      selectedIndex = null;
      editingIndex = null;
      draftTextRegion = null;
      draftText = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final page = data;
    final filteredIndexes = _filteredIndexes;
    final pdfEntries = _filteredPdfEntries;
    final pdfTotalCount = pageData.fold<int>(
      0,
      (count, page) => count + (page?.res.length ?? 0),
    );
    final selectedItem = selectedIndex == null || page == null
        ? null
        : page.res[selectedIndex!];

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      body: SafeArea(
        child: Column(
          children: [
            _Header(
              pageLabel: viewerMode == ViewerMode.pdf
                  ? 'PDF'
                  : selectedPage.label,
              totalCount: viewerMode == ViewerMode.pdf
                  ? pdfTotalCount
                  : page?.res.length ?? 0,
              visibleCount: viewerMode == ViewerMode.pdf
                  ? pdfEntries.length
                  : filteredIndexes.length,
              selectedItem: selectedItem,
            ),
            _ViewerModeBar(mode: viewerMode, onModeSelected: _setViewerMode),
            if (viewerMode == ViewerMode.images)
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

    final selectedItem = selectedIndex == null
        ? null
        : page.res[selectedIndex!];
    final isEditing = editingIndex != null && editingIndex == selectedIndex;
    final visibleItems = List<OcrItem>.of(page.res);
    if (isEditing && selectedIndex != null && draftTextRegion != null) {
      visibleItems[selectedIndex!] = visibleItems[selectedIndex!].copyWith(
        text: draftText,
        textRegion: draftTextRegion,
      );
    }
    final editorItem = isEditing && selectedIndex != null
        ? visibleItems[selectedIndex!]
        : selectedItem;
    final pdfEntries = _filteredPdfEntries;

    return Row(
      children: [
        SizedBox(
          width: 380,
          child: _InspectorPanel(
            controller: _searchController,
            query: query,
            filter: confidenceFilter,
            sourceLabel: viewerMode == ViewerMode.pdf
                ? 'All viewer JSON fields'
                : selectedPage.jsonAsset,
            selectedItem: isEditing ? editorItem : null,
            isEditing: isEditing,
            onQueryChanged: _setQuery,
            onFilterChanged: _setConfidenceFilter,
            onStartEdit: _startEditingSelected,
            onDraftTextChanged: _updateDraftText,
            onDraftRectChanged: _updateDraftRect,
            onSaveEdit: _saveEditingSelected,
            onCopyJson: _copyCurrentJson,
            child: viewerMode == ViewerMode.pdf
                ? _PdfConsolidatedList(
                    entries: pdfEntries,
                    selectedPageIndex: selectedPageIndex,
                    selectedItemIndex: selectedIndex,
                    editingPageIndex: isEditing ? selectedPageIndex : null,
                    editingItemIndex: editingIndex,
                    onTap: _selectPdfItem,
                    onEdit: _startEditingPdfItem,
                    onSave: _saveEditingPdfItem,
                  )
                : OcrListWidget(
                    items: page.res,
                    visibleIndexes: filteredIndexes,
                    selectedIndex: selectedIndex,
                    editingIndex: editingIndex,
                    onTap: _selectItem,
                    onEdit: _startEditingItem,
                    onSave: _saveEditingItem,
                  ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(child: _buildViewerPane(page, visibleItems, isEditing)),
      ],
    );
  }

  Widget _buildViewerPane(
    OcrPageResult page,
    List<OcrItem> visibleItems,
    bool isEditing,
  ) {
    if (viewerMode == ViewerMode.pdf) {
      if (pdfErrorMessage != null) {
        return _InlineErrorCard(
          message: pdfErrorMessage!,
          onRetry: _ensurePdfPagesLoaded,
        );
      }

      if (isPdfLoading || pageData.any((page) => page == null)) {
        return const Center(child: CircularProgressIndicator());
      }

      final pdfPages = <PdfImagePage>[];
      for (var index = 0; index < _viewerPages.length; index++) {
        final pageDataItem = pageData[index];
        if (pageDataItem == null) continue;
        pdfPages.add(
          PdfImagePage(
            imagePath: _viewerPages[index].imageAsset,
            items: index == selectedPageIndex ? visibleItems : pageDataItem.res,
            bbox: pageDataItem.bbox,
          ),
        );
      }

      return PdfStackViewer(
        pages: pdfPages,
        selectedPageIndex: selectedPageIndex,
        selectedItemIndex: selectedIndex,
        isEditing: isEditing,
        onPageSelected: _selectPage,
        onTextRegionChanged: _updateDraftTextRegion,
      );
    }

    return ImageWithBoxes(
      key: ValueKey(selectedPage.imageAsset),
      imagePath: selectedPage.imageAsset,
      items: visibleItems,
      selectedIndex: selectedIndex,
      bbox: page.bbox,
      isEditing: isEditing,
      onTextRegionChanged: _updateDraftTextRegion,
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

class _ViewerModeBar extends StatelessWidget {
  final ViewerMode mode;
  final ValueChanged<ViewerMode> onModeSelected;

  const _ViewerModeBar({required this.mode, required this.onModeSelected});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      alignment: Alignment.centerLeft,
      child: SegmentedButton<ViewerMode>(
        segments: const [
          ButtonSegment(
            value: ViewerMode.images,
            icon: Icon(Icons.image_outlined),
            label: Text('Images'),
          ),
          ButtonSegment(
            value: ViewerMode.pdf,
            icon: Icon(Icons.picture_as_pdf_outlined),
            label: Text('PDF'),
          ),
        ],
        selected: {mode},
        onSelectionChanged: (selection) => onModeSelected(selection.first),
      ),
    );
  }
}

class _InlineErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _InlineErrorCard({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, color: theme.colorScheme.error),
              const SizedBox(height: 10),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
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
  final String sourceLabel;
  final OcrItem? selectedItem;
  final bool isEditing;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<ConfidenceFilter> onFilterChanged;
  final VoidCallback onStartEdit;
  final ValueChanged<String> onDraftTextChanged;
  final ValueChanged<Rect> onDraftRectChanged;
  final VoidCallback onSaveEdit;
  final VoidCallback onCopyJson;
  final Widget child;

  const _InspectorPanel({
    required this.controller,
    required this.query,
    required this.filter,
    required this.sourceLabel,
    required this.selectedItem,
    required this.isEditing,
    required this.onQueryChanged,
    required this.onFilterChanged,
    required this.onStartEdit,
    required this.onDraftTextChanged,
    required this.onDraftRectChanged,
    required this.onSaveEdit,
    required this.onCopyJson,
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
                Row(
                  children: [
                    Expanded(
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
                            sourceLabel.contains('/')
                                ? _assetName(sourceLabel)
                                : sourceLabel,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Copy updated JSON',
                      onPressed: onCopyJson,
                      icon: const Icon(Icons.copy),
                    ),
                  ],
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
                if (isEditing && selectedItem != null) ...[
                  const SizedBox(height: 12),
                  _SelectedBoxEditor(
                    item: selectedItem,
                    isEditing: isEditing,
                    onStartEdit: onStartEdit,
                    onTextChanged: onDraftTextChanged,
                    onRectChanged: onDraftRectChanged,
                    onSaveEdit: onSaveEdit,
                  ),
                ],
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

class _PdfFieldEntry {
  final int pageIndex;
  final int itemIndex;
  final OcrItem item;
  final String pageLabel;

  const _PdfFieldEntry({
    required this.pageIndex,
    required this.itemIndex,
    required this.item,
    required this.pageLabel,
  });
}

class _PdfConsolidatedList extends StatelessWidget {
  final List<_PdfFieldEntry> entries;
  final int selectedPageIndex;
  final int? selectedItemIndex;
  final int? editingPageIndex;
  final int? editingItemIndex;
  final ValueChanged<_PdfFieldEntry> onTap;
  final ValueChanged<_PdfFieldEntry> onEdit;
  final ValueChanged<_PdfFieldEntry> onSave;

  const _PdfConsolidatedList({
    required this.entries,
    required this.selectedPageIndex,
    required this.selectedItemIndex,
    required this.editingPageIndex,
    required this.editingItemIndex,
    required this.onTap,
    required this.onEdit,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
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
      itemCount: entries.length,
      separatorBuilder: (_, index) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final entry = entries[index];
        final item = entry.item;
        final isSelected =
            selectedPageIndex == entry.pageIndex &&
            selectedItemIndex == entry.itemIndex;
        final isEditing =
            editingPageIndex == entry.pageIndex &&
            editingItemIndex == entry.itemIndex;
        final rect = item.boundingRect;
        final confidence = (item.confidence * 100).toStringAsFixed(1);

        return Material(
          color: isSelected ? const Color(0xFFEFF6FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => onTap(entry),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFF93C5FD)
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
                      const SizedBox(width: 8),
                      _PageBadge(label: entry.pageLabel),
                      const SizedBox(width: 6),
                      _ConfidenceBadge(
                        confidence: item.confidence,
                        label: '$confidence%',
                      ),
                      const SizedBox(width: 6),
                      IconButton.filledTonal(
                        tooltip: isEditing ? 'Save field' : 'Edit field',
                        onPressed: () =>
                            isEditing ? onSave(entry) : onEdit(entry),
                        icon: Icon(
                          isEditing ? Icons.check : Icons.edit_outlined,
                          size: 18,
                        ),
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

class _PageBadge extends StatelessWidget {
  final String label;

  const _PageBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFE0F2FE),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFF075985),
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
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

class _SelectedBoxEditor extends StatelessWidget {
  final OcrItem? item;
  final bool isEditing;
  final VoidCallback onStartEdit;
  final ValueChanged<String> onTextChanged;
  final ValueChanged<Rect> onRectChanged;
  final VoidCallback onSaveEdit;

  const _SelectedBoxEditor({
    required this.item,
    required this.isEditing,
    required this.onStartEdit,
    required this.onTextChanged,
    required this.onRectChanged,
    required this.onSaveEdit,
  });

  @override
  Widget build(BuildContext context) {
    final selected = item;
    if (selected == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F9FB),
          border: Border.all(color: const Color(0xFFD8DEE6)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text(
          'Select an OCR row to edit its box.',
          style: TextStyle(color: Colors.black54),
        ),
      );
    }

    final rect = selected.boundingRect;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F9FB),
        border: Border.all(color: const Color(0xFFD8DEE6)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isEditing ? 'Editing box' : 'Selected box',
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (isEditing)
                FilledButton.icon(
                  onPressed: onSaveEdit,
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text('Save'),
                )
              else
                OutlinedButton.icon(
                  onPressed: onStartEdit,
                  icon: const Icon(Icons.edit, size: 18),
                  label: const Text('Edit'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextFormField(
            key: ValueKey(
              isEditing ? 'field-editing' : 'field-${selected.text}',
            ),
            initialValue: selected.text,
            readOnly: !isEditing,
            decoration: InputDecoration(
              labelText: 'Field name',
              prefixIcon: const Icon(Icons.label_outline),
              isDense: true,
              filled: true,
              fillColor: isEditing ? Colors.white : const Color(0xFFEFF3F7),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onChanged: isEditing ? onTextChanged : null,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _CoordinateField(
                  label: 'Left',
                  value: rect.left,
                  isEditing: isEditing,
                  onChanged: (value) => onRectChanged(
                    Rect.fromLTRB(value, rect.top, rect.right, rect.bottom),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CoordinateField(
                  label: 'Top',
                  value: rect.top,
                  isEditing: isEditing,
                  onChanged: (value) => onRectChanged(
                    Rect.fromLTRB(rect.left, value, rect.right, rect.bottom),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _CoordinateField(
                  label: 'Right',
                  value: rect.right,
                  isEditing: isEditing,
                  onChanged: (value) => onRectChanged(
                    Rect.fromLTRB(rect.left, rect.top, value, rect.bottom),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CoordinateField(
                  label: 'Bottom',
                  value: rect.bottom,
                  isEditing: isEditing,
                  onChanged: (value) => onRectChanged(
                    Rect.fromLTRB(rect.left, rect.top, rect.right, value),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CoordinateField extends StatelessWidget {
  final String label;
  final double value;
  final bool isEditing;
  final ValueChanged<double> onChanged;

  const _CoordinateField({
    required this.label,
    required this.value,
    required this.isEditing,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      key: ValueKey('$label-${value.toStringAsFixed(2)}'),
      initialValue: value.toStringAsFixed(1),
      readOnly: !isEditing,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: isEditing ? const Icon(Icons.keyboard_return) : null,
        isDense: true,
        filled: true,
        fillColor: isEditing ? Colors.white : const Color(0xFFEFF3F7),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onFieldSubmitted: (text) {
        final parsed = double.tryParse(text.trim());
        if (parsed != null) onChanged(parsed);
      },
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

List<ocr.Point> _rectToTextRegion(Rect rect) {
  final normalized = Rect.fromLTRB(
    rect.left < rect.right ? rect.left : rect.right,
    rect.top < rect.bottom ? rect.top : rect.bottom,
    rect.left < rect.right ? rect.right : rect.left,
    rect.top < rect.bottom ? rect.bottom : rect.top,
  );

  return [
    ocr.Point(normalized.left, normalized.top),
    ocr.Point(normalized.right, normalized.top),
    ocr.Point(normalized.right, normalized.bottom),
    ocr.Point(normalized.left, normalized.bottom),
  ];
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
