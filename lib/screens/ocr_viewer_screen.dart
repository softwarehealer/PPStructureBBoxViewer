import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/ocr_item.dart';
import '../models/ocr_page_result.dart';
import '../models/point.dart' as ocr;
import '../services/generic_json_parser.dart';
import '../services/local_file_picker.dart';
import '../services/ppstructure_api_client.dart';
import '../widgets/image_with_boxes.dart';
import '../widgets/ocr_list_widget.dart';

enum ViewerMode { images, pdf, imported }

enum ViewerEntryPoint { ppstructureViewer, customViewer, processor }

enum _JsonSource { files, paste }

class _JsonInput {
  final String name;
  final String text;

  const _JsonInput({required this.name, required this.text});
}

class _ResolvedJsonInput {
  final String name;
  final Object? value;

  const _ResolvedJsonInput({required this.name, required this.value});
}

class OcrViewerScreen extends StatefulWidget {
  final ViewerEntryPoint entryPoint;
  final String title;

  const OcrViewerScreen({
    super.key,
    this.entryPoint = ViewerEntryPoint.ppstructureViewer,
    this.title = 'OCR Box Viewer',
  });

  @override
  State<OcrViewerScreen> createState() => _OcrViewerScreenState();
}

class _OcrViewerScreenState extends State<OcrViewerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final PPStructureApiClient _apiClient = PPStructureApiClient();

  OcrPageResult? data;
  final List<_ViewerPageSpec> importedPages = [];
  final List<OcrPageResult?> importedPageData = [];
  final List<Uint8List?> importedImageBytes = [];
  final List<_ViewerPageSpec> customPages = [];
  final List<OcrPageResult?> customPageData = [];
  final List<Uint8List?> customImageBytes = [];
  int selectedPageIndex = 0;
  int? selectedIndex;
  int? editingIndex;
  List<ocr.Point>? draftTextRegion;
  String? draftText;
  String query = '';
  ViewerMode viewerMode = ViewerMode.images;
  bool isLoading = false;
  String? errorMessage;
  Timer? _processingTimer;
  DateTime? _processingStartedAt;
  Duration _processingElapsed = Duration.zero;
  Duration? _processingEstimate;
  int? _processingPageEstimate;

  bool get _isCustomMode => viewerMode == ViewerMode.imported;

  bool get _isProcessor => widget.entryPoint == ViewerEntryPoint.processor;

  bool get _isCustomViewer =>
      widget.entryPoint == ViewerEntryPoint.customViewer;

  bool get _showProcessAction => _isProcessor;

  bool get _showViewerModeTabs => !_isProcessor && !_isCustomViewer;

  bool get _showCustomModeTab => _isCustomViewer;

  List<_ViewerPageSpec> get _activePages =>
      _isCustomMode ? customPages : importedPages;

  List<OcrPageResult?> get _activePageData =>
      _isCustomMode ? customPageData : importedPageData;

  List<Uint8List?> get _activeImageBytes =>
      _isCustomMode ? customImageBytes : importedImageBytes;

  _ViewerPageSpec? get selectedPage {
    final pages = _activePages;
    if (selectedPageIndex < 0 || selectedPageIndex >= pages.length) return null;
    return pages[selectedPageIndex];
  }

  Uint8List? _imageBytesForPage(int index) {
    final bytes = _activeImageBytes;
    if (index < 0 || index >= bytes.length) return null;
    return bytes[index];
  }

  @override
  void initState() {
    super.initState();
    if (_isCustomViewer) {
      viewerMode = ViewerMode.imported;
    }
  }

  @override
  void reassemble() {
    super.reassemble();
  }

  @override
  void dispose() {
    _processingTimer?.cancel();
    _searchController.dispose();
    super.dispose();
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

      if (matchesText) {
        indexes.add(index);
      }
    }

    return indexes;
  }

  List<_PdfFieldEntry> get _filteredPdfEntries {
    final normalizedQuery = query.trim().toLowerCase();
    final entries = <_PdfFieldEntry>[];

    final activeData = _activePageData;
    final activePages = _activePages;
    for (var pageIndex = 0; pageIndex < activeData.length; pageIndex++) {
      final page = activeData[pageIndex];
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
        if (!matchesText) continue;

        entries.add(
          _PdfFieldEntry(
            pageIndex: pageIndex,
            itemIndex: itemIndex,
            item: item,
            pageLabel: activePages[pageIndex].label,
          ),
        );
      }
    }

    return entries;
  }

  void _selectPage(int index) {
    final activeData = _activePageData;
    if (index < 0 || index >= activeData.length) return;
    if (index == selectedPageIndex) return;
    setState(() {
      selectedPageIndex = index;
      selectedIndex = null;
      editingIndex = null;
      draftTextRegion = null;
      draftText = null;
      data = activeData[index];
      isLoading = data == null;
    });
  }

  void _setQuery(String value) {
    setState(() {
      query = value;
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
      data = _activePageData[entry.pageIndex];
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
      data = _activePageData[entry.pageIndex];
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
      _activePageData[selectedPageIndex] = updatedPage;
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

  Future<void> _deleteItem(int index) async {
    await _deleteField(pageIndex: selectedPageIndex, itemIndex: index);
  }

  Future<void> _deletePdfItem(_PdfFieldEntry entry) async {
    await _deleteField(pageIndex: entry.pageIndex, itemIndex: entry.itemIndex);
  }

  Future<void> _deleteSelectedItem() async {
    final selected = selectedIndex;
    if (selected == null) return;
    await _deleteField(pageIndex: selectedPageIndex, itemIndex: selected);
  }

  Future<void> _deleteField({
    required int pageIndex,
    required int itemIndex,
  }) async {
    final activeData = _activePageData;
    if (pageIndex < 0 || pageIndex >= activeData.length) return;
    final page = activeData[pageIndex];
    if (page == null || itemIndex < 0 || itemIndex >= page.res.length) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete field?'),
        content: Text(
          'Delete "${page.res[itemIndex].text}" from ${_activePages[pageIndex].label}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final updatedItems = List<OcrItem>.of(page.res)..removeAt(itemIndex);
    final updatedPage = page.copyWith(res: updatedItems);
    setState(() {
      activeData[pageIndex] = updatedPage;
      if (selectedPageIndex == pageIndex) {
        data = updatedPage;
      }
      if (selectedPageIndex == pageIndex && selectedIndex != null) {
        if (selectedIndex == itemIndex) {
          selectedIndex = null;
          editingIndex = null;
          draftTextRegion = null;
          draftText = null;
        } else if (selectedIndex! > itemIndex) {
          selectedIndex = selectedIndex! - 1;
        }
      }
      if (selectedPageIndex == pageIndex && editingIndex != null) {
        if (editingIndex == itemIndex) {
          editingIndex = null;
          draftTextRegion = null;
          draftText = null;
        } else if (editingIndex! > itemIndex) {
          editingIndex = editingIndex! - 1;
        }
      }
    });
  }

  void _createField() {
    final page = data;
    if (page == null) return;

    final width = page.bbox.length >= 3 ? page.bbox[2] : 1000.0;
    final height = page.bbox.length >= 4 ? page.bbox[3] : 1400.0;
    final left = (width / 2) - 80;
    final top = (height / 2) - 18;
    final rect = Rect.fromLTWH(left, top, 160, 36);
    final newItem = OcrItem(
      text: 'new_field_${page.res.length + 1}',
      confidence: 1,
      hasConfidence: false,
      textRegion: _rectToTextRegion(rect),
    );
    final updatedPage = page.copyWith(res: [...page.res, newItem]);
    final newIndex = updatedPage.res.length - 1;

    setState(() {
      data = updatedPage;
      _activePageData[selectedPageIndex] = updatedPage;
      selectedIndex = newIndex;
      editingIndex = newIndex;
      draftText = newItem.text;
      draftTextRegion = List<ocr.Point>.of(newItem.textRegion);
    });
  }

  Future<void> _copyCurrentJson() async {
    final page = data;
    if (page == null) return;

    const encoder = JsonEncoder.withIndent('  ');
    await Clipboard.setData(
      ClipboardData(text: encoder.convert(_exportCurrentPageJson(page))),
    );
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${selectedPage?.label ?? 'Page'} JSON copied')),
    );
  }

  Object _exportCurrentPageJson(OcrPageResult page) {
    if (viewerMode != ViewerMode.imported || page.sourceJson == null) {
      return page.toJson();
    }

    final exported = json.decode(json.encode(page.sourceJson));
    for (final item in page.res) {
      final path = item.sourcePath;
      final value = _regionForSourceFormat(item);
      if (path == null || path.isEmpty) {
        _setTopLevelValue(exported, item.text, value);
      } else {
        final isStructuredTextRegion =
            item.sourceBoxFormat == 'paddle_text_region';
        _setNestedValue(
          exported,
          path,
          value,
          replacementKey: isStructuredTextRegion ? null : item.text,
        );
        final textPath = item.sourceTextPath;
        if (isStructuredTextRegion && textPath != null) {
          _setNestedValue(exported, textPath, item.text);
        }
      }
    }
    return exported ?? page.toJson();
  }

  Object _regionForSourceFormat(OcrItem item) {
    final rect = item.boundingRect;
    switch (item.sourceBoxFormat) {
      case 'flat4':
        return [rect.left, rect.top, rect.right, rect.bottom];
      case 'points2':
        return [
          [rect.left, rect.top],
          [rect.right, rect.bottom],
        ];
      case 'points4':
      default:
        return item.textRegion.map((point) => point.toJson()).toList();
    }
  }

  void _setTopLevelValue(Object? target, String key, Object value) {
    if (target is Map) {
      target[key] = value;
    }
  }

  void _setNestedValue(
    Object? target,
    List<Object> path,
    Object value, {
    String? replacementKey,
  }) {
    Object? current = target;
    for (var index = 0; index < path.length - 1; index++) {
      final key = path[index];
      if (current is Map) {
        current = current[key];
      } else if (current is List && key is int) {
        if (key < 0 || key >= current.length) return;
        current = current[key];
      } else {
        return;
      }
    }

    final last = path.last;
    if (current is Map) {
      if (replacementKey != null && replacementKey.isNotEmpty && last is! int) {
        current.remove(last);
        current[replacementKey] = value;
      } else {
        current[last] = value;
      }
    } else if (current is List && last is int) {
      if (last < 0 || last >= current.length) return;
      current[last] = value;
    }
  }

  Future<void> _setViewerMode(ViewerMode mode) async {
    if (viewerMode == mode) return;

    setState(() {
      viewerMode = mode;
      selectedPageIndex = 0;
      selectedIndex = null;
      editingIndex = null;
      draftTextRegion = null;
      draftText = null;
      final activeData = _activePageData;
      data = activeData.isEmpty ? null : activeData.first;
      isLoading = false;
    });

    if (_activePages.isEmpty) {
      await _importFiles();
    }
  }

  void _clearWorkingSet() {
    setState(() {
      if (viewerMode == ViewerMode.imported) {
        customPages.clear();
        customPageData.clear();
        customImageBytes.clear();
      } else {
        importedPages.clear();
        importedPageData.clear();
        importedImageBytes.clear();
      }
      selectedPageIndex = 0;
      selectedIndex = null;
      editingIndex = null;
      draftTextRegion = null;
      draftText = null;
      data = null;
      errorMessage = null;
      isLoading = false;
    });
  }

  Future<void> _processWithApi() async {
    final files = await pickLocalFiles(
      extensions: const ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
      dialogTitle: 'Select PDF or image for PPStructure API',
    );
    if (files.isEmpty) return;

    final pdfFiles = files
        .where((file) => file.name.toLowerCase().endsWith('.pdf'))
        .toList();
    if (pdfFiles.isNotEmpty && files.length > 1) {
      setState(() {
        errorMessage = 'Select either one PDF or one/more images, not both.';
      });
      return;
    }

    final estimatedPages = pdfFiles.isEmpty ? files.length : null;
    _startProcessingTimer(estimatedPages);
    setState(() {
      isLoading = true;
      errorMessage = null;
      selectedPageIndex = 0;
      selectedIndex = null;
      editingIndex = null;
      draftTextRegion = null;
      draftText = null;
    });

    try {
      final response = await _apiClient.processFiles(files);
      if (response.pages.isEmpty) {
        throw const PPStructureApiException(
          'PPStructure API returned no pages.',
        );
      }

      final pages = <_ViewerPageSpec>[];
      final pageData = <OcrPageResult?>[];
      final imageBytes = <Uint8List?>[];
      for (var index = 0; index < response.pages.length; index++) {
        final apiPage = response.pages[index];
        final label = response.isPdf
            ? 'Page ${index + 1}'
            : 'Image ${index + 1}';
        pages.add(
          _ViewerPageSpec(
            key: 'api-${response.filename}-$index',
            label: label,
            imageAsset: apiPage.imageName,
            jsonAsset: apiPage.success
                ? 'API: ${apiPage.imageName}'
                : 'API error: ${apiPage.imageName}',
          ),
        );
        pageData.add(
          apiPage.viewerResult.copyWith(sourceJson: apiPage.rawResult),
        );
        imageBytes.add(apiPage.imageBytes);
      }

      if (!mounted) return;
      setState(() {
        viewerMode = response.isPdf ? ViewerMode.pdf : ViewerMode.images;
        importedPages
          ..clear()
          ..addAll(pages);
        importedPageData
          ..clear()
          ..addAll(pageData);
        importedImageBytes
          ..clear()
          ..addAll(imageBytes);
        selectedPageIndex = 0;
        selectedIndex = null;
        editingIndex = null;
        draftTextRegion = null;
        draftText = null;
        data = pageData.first;
        isLoading = false;
        errorMessage = response.failedPages > 0
            ? '${response.failedPages} page${response.failedPages == 1 ? '' : 's'} failed. Select each empty/error page for details in server logs.'
            : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        errorMessage = error.toString();
      });
    } finally {
      _stopProcessingTimer();
    }
  }

  void _startProcessingTimer(int? pageCount) {
    _processingTimer?.cancel();
    _processingStartedAt = DateTime.now();
    _processingElapsed = Duration.zero;
    _processingPageEstimate = pageCount;
    _processingEstimate = pageCount == null
        ? null
        : _estimateProcessingDuration(pageCount);
    _processingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _processingStartedAt == null) return;
      setState(() {
        _processingElapsed = DateTime.now().difference(_processingStartedAt!);
      });
    });
  }

  void _stopProcessingTimer() {
    _processingTimer?.cancel();
    _processingTimer = null;
  }

  Duration _estimateProcessingDuration(int pageCount) {
    if (pageCount <= 0) return const Duration(seconds: 15);
    return Duration(seconds: 15 + 8 + ((pageCount - 1) * 7));
  }

  Future<void> _importFiles() async {
    final imageFiles = await pickLocalFiles(
      extensions: const ['png', 'jpg', 'jpeg', 'webp'],
      dialogTitle: 'Select image files in page order',
    );
    if (imageFiles.isEmpty) return;

    final jsonInputs = await _pickJsonInputs(imageFiles.length);
    if (jsonInputs.isEmpty) return;

    final resolvedJsonInputs = _resolveJsonInputsForImages(
      jsonInputs,
      imageFiles.length,
    );
    if (resolvedJsonInputs == null) return;

    if (resolvedJsonInputs.length != imageFiles.length) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Select or paste exactly ${imageFiles.length} JSON file${imageFiles.length == 1 ? '' : 's'} to match the images.',
          ),
        ),
      );
      return;
    }

    final pages = <_ViewerPageSpec>[];
    final loaded = <OcrPageResult?>[];
    final imageBytes = <Uint8List?>[];
    for (var index = 0; index < imageFiles.length; index++) {
      final jsonInput = resolvedJsonInputs[index];
      final imageFile = imageFiles[index];
      final label = 'Imported ${index + 1}';
      pages.add(
        _ViewerPageSpec(
          key: 'imported-$index',
          label: label,
          imageAsset: imageFile.path ?? imageFile.name,
          jsonAsset: jsonInput.name,
        ),
      );
      loaded.add(_parseImportedJson(jsonInput.value, pageName: jsonInput.name));
      imageBytes.add(imageFile.bytes);
    }

    if (!mounted) return;
    setState(() {
      final targetPages = _isCustomMode ? customPages : importedPages;
      final targetData = _isCustomMode ? customPageData : importedPageData;
      final targetBytes = _isCustomMode ? customImageBytes : importedImageBytes;
      targetPages
        ..clear()
        ..addAll(pages);
      targetData
        ..clear()
        ..addAll(loaded);
      targetBytes
        ..clear()
        ..addAll(imageBytes);
      selectedPageIndex = 0;
      selectedIndex = null;
      editingIndex = null;
      draftTextRegion = null;
      draftText = null;
      data = targetData.first;
      isLoading = false;
      errorMessage = null;
    });
  }

  List<_ResolvedJsonInput>? _resolveJsonInputsForImages(
    List<_JsonInput> inputs,
    int imageCount,
  ) {
    final parsed = <_ResolvedJsonInput>[];
    for (var index = 0; index < inputs.length; index++) {
      final input = inputs[index];
      try {
        parsed.add(
          _ResolvedJsonInput(name: input.name, value: json.decode(input.text)),
        );
      } on FormatException catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Invalid JSON ${index + 1}: ${error.message}'),
            ),
          );
        }
        return null;
      }
    }

    if (parsed.length == 1 && imageCount > 1 && parsed.first.value is List) {
      final list = parsed.first.value as List;
      if (list.length == imageCount) {
        return [
          for (var index = 0; index < list.length; index++)
            _ResolvedJsonInput(
              name: '${parsed.first.name} [${index + 1}]',
              value: list[index],
            ),
        ];
      }
    }

    return parsed;
  }

  Future<void> _replaceCurrentImage() async {
    final page = selectedPage;
    if (page == null) return;

    final files = await pickLocalFiles(
      extensions: const ['png', 'jpg', 'jpeg', 'webp'],
      dialogTitle: 'Select replacement image',
    );
    if (files.isEmpty) return;

    final file = files.first;
    setState(() {
      _activePages[selectedPageIndex] = page.copyWith(
        imageAsset: file.path ?? file.name,
      );
      _activeImageBytes[selectedPageIndex] = file.bytes;
    });
  }

  Future<void> _replaceCurrentJson() async {
    if (selectedPageIndex < 0 || selectedPageIndex >= _activePageData.length) {
      return;
    }

    final inputs = await _pickJsonInputs(1);
    if (inputs.isEmpty) return;

    final resolved = _resolveJsonInputsForImages(inputs, _activePages.length);
    if (resolved == null || resolved.isEmpty) return;

    final jsonInput = resolved.length == _activePages.length
        ? resolved[selectedPageIndex]
        : resolved.first;
    final updatedPage = _parseImportedJson(
      jsonInput.value,
      pageName: jsonInput.name,
    );
    final currentPage = selectedPage;

    setState(() {
      if (currentPage != null) {
        _activePages[selectedPageIndex] = currentPage.copyWith(
          jsonAsset: jsonInput.name,
        );
      }
      _activePageData[selectedPageIndex] = updatedPage;
      data = updatedPage;
      selectedIndex = null;
      editingIndex = null;
      draftTextRegion = null;
      draftText = null;
    });
  }

  OcrPageResult _parseImportedJson(Object? parsed, {required String pageName}) {
    if (viewerMode == ViewerMode.imported) {
      return parseGenericOcrJson(
        parsed,
        pageName: pageName,
        preferPaddleResult: false,
      );
    }

    if (parsed is Map<String, dynamic>) {
      try {
        return OcrPageResult.fromJson(parsed);
      } catch (_) {
        return parseGenericOcrJson(parsed, pageName: pageName);
      }
    }

    return parseGenericOcrJson(parsed, pageName: pageName);
  }

  Future<List<_JsonInput>> _pickJsonInputs(int expectedCount) async {
    final source = await showDialog<_JsonSource>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add JSON for selected images'),
          content: Text(
            'You selected $expectedCount image${expectedCount == 1 ? '' : 's'}. Add matching JSON in the same order.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop(_JsonSource.paste),
              icon: const Icon(Icons.content_paste),
              label: const Text('Paste JSON'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(_JsonSource.files),
              icon: const Icon(Icons.folder_open),
              label: const Text('Open JSON files'),
            ),
          ],
        );
      },
    );

    switch (source) {
      case _JsonSource.files:
        final jsonFiles = await pickLocalFiles(
          extensions: const ['json'],
          dialogTitle: 'Select JSON files in matching page order',
        );
        return jsonFiles
            .map(
              (file) => _JsonInput(
                name: file.path ?? file.name,
                text: utf8.decode(file.bytes),
              ),
            )
            .toList();
      case _JsonSource.paste:
        return _pasteJsonInputs(expectedCount);
      case null:
        return const [];
    }
  }

  Future<List<_JsonInput>> _pasteJsonInputs(int expectedCount) async {
    final controllers = List.generate(
      expectedCount,
      (_) => TextEditingController(),
    );
    try {
      final result = await showDialog<List<_JsonInput>>(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text('Paste JSON'),
            content: SizedBox(
              width: 680,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var index = 0; index < expectedCount; index++) ...[
                      TextField(
                        controller: controllers[index],
                        minLines: 4,
                        maxLines: 8,
                        decoration: InputDecoration(
                          labelText: 'JSON for image ${index + 1}',
                          alignLabelWithHint: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      if (index != expectedCount - 1)
                        const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final inputs = <_JsonInput>[];
                  for (var index = 0; index < controllers.length; index++) {
                    final text = controllers[index].text.trim();
                    if (text.isEmpty) continue;
                    inputs.add(
                      _JsonInput(name: 'pasted_${index + 1}.json', text: text),
                    );
                  }
                  Navigator.of(context).pop(inputs);
                },
                child: const Text('Use pasted JSON'),
              ),
            ],
          );
        },
      );
      return result ?? const [];
    } finally {
      for (final controller in controllers) {
        controller.dispose();
      }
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
    final activeData = _activePageData;
    final pdfTotalCount = activeData.fold<int>(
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
              title: widget.title,
              onBack: () => Navigator.of(context).maybePop(),
              pageLabel: viewerMode == ViewerMode.pdf
                  ? 'PDF'
                  : selectedPage?.label ?? 'Imported',
              totalCount: viewerMode == ViewerMode.pdf
                  ? pdfTotalCount
                  : page?.res.length ?? 0,
              visibleCount: viewerMode == ViewerMode.pdf
                  ? pdfEntries.length
                  : filteredIndexes.length,
              selectedItem: selectedItem,
            ),
            _ViewerModeBar(
              mode: viewerMode,
              onModeSelected: _setViewerMode,
              canReplace: _activePages.isNotEmpty,
              onReplaceImage: _replaceCurrentImage,
              onReplaceJson: _replaceCurrentJson,
              showViewerModeTabs: _showViewerModeTabs,
              showCustomModeTab: _showCustomModeTab,
              showProcessAction: _showProcessAction,
              onProcessWithApi: _processWithApi,
              onClear: _clearWorkingSet,
            ),
            if (viewerMode != ViewerMode.pdf && _activePages.isNotEmpty)
              _PageTabs(
                pages: _activePages,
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
      return Center(
        child: _ProcessingStatus(
          elapsed: _processingElapsed,
          estimate: _processingEstimate,
          pageEstimate: _processingPageEstimate,
        ),
      );
    }

    if (_activePages.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (errorMessage != null) ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Text(
                  errorMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (_showProcessAction)
              FilledButton.icon(
                onPressed: _processWithApi,
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('Process via API'),
              )
            else
              FilledButton.icon(
                onPressed: _importFiles,
                icon: const Icon(Icons.folder_open),
                label: Text(
                  _isCustomViewer
                      ? 'Import custom files'
                      : 'Import images and JSON',
                ),
              ),
            if (_showProcessAction) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _importFiles,
                icon: const Icon(Icons.folder_open),
                label: const Text('Import existing JSON'),
              ),
            ],
          ],
        ),
      );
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
                    errorMessage ??
                        'Import images and matching JSON files to begin.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _showProcessAction
                        ? _processWithApi
                        : _importFiles,
                    icon: Icon(
                      _showProcessAction
                          ? Icons.cloud_upload_outlined
                          : Icons.folder_open,
                    ),
                    label: Text(
                      _showProcessAction ? 'Process via API' : 'Import files',
                    ),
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
            sourceLabel: viewerMode == ViewerMode.pdf
                ? 'All viewer JSON fields'
                : selectedPage?.jsonAsset ?? 'Imported fields',
            selectedItem: isEditing ? editorItem : null,
            isEditing: isEditing,
            onQueryChanged: _setQuery,
            onStartEdit: _startEditingSelected,
            onDraftTextChanged: _updateDraftText,
            onDraftRectChanged: _updateDraftRect,
            onSaveEdit: _saveEditingSelected,
            onDeleteSelected: _deleteSelectedItem,
            onCreateField: _createField,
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
                    onDelete: _deletePdfItem,
                  )
                : OcrListWidget(
                    items: page.res,
                    visibleIndexes: filteredIndexes,
                    selectedIndex: selectedIndex,
                    editingIndex: editingIndex,
                    onTap: _selectItem,
                    onEdit: _startEditingItem,
                    onSave: _saveEditingItem,
                    onDelete: _deleteItem,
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
      final pdfPages = <PdfImagePage>[];
      for (var index = 0; index < _activePages.length; index++) {
        final pageDataItem = _activePageData[index];
        if (pageDataItem == null) continue;
        pdfPages.add(
          PdfImagePage(
            imagePath: _activePages[index].imageAsset,
            imageBytes: _imageBytesForPage(index),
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
      key: ValueKey(selectedPage?.imageAsset),
      imagePath: selectedPage?.imageAsset ?? '',
      imageBytes: _imageBytesForPage(selectedPageIndex),
      items: visibleItems,
      selectedIndex: selectedIndex,
      bbox: page.bbox,
      isEditing: isEditing,
      onTextRegionChanged: _updateDraftTextRegion,
    );
  }
}

class _ProcessingStatus extends StatelessWidget {
  final Duration elapsed;
  final Duration? estimate;
  final int? pageEstimate;

  const _ProcessingStatus({
    required this.elapsed,
    required this.estimate,
    required this.pageEstimate,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = estimate == null || estimate!.inMilliseconds == 0
        ? null
        : (elapsed.inMilliseconds / estimate!.inMilliseconds).clamp(0.0, 1.0);

    return Container(
      width: 420,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE3E7EC)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Processing with PPStructure',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LinearProgressIndicator(value: progress),
          const SizedBox(height: 12),
          Text(
            estimate == null
                ? 'Elapsed ${_formatDuration(elapsed)}. PDF page count is being determined by the backend.'
                : 'Elapsed ${_formatDuration(elapsed)} of estimated ${_formatDuration(estimate!)} for ${pageEstimate ?? 0} page${pageEstimate == 1 ? '' : 's'}.',
            style: theme.textTheme.bodyMedium?.copyWith(color: Colors.black54),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String title;
  final VoidCallback? onBack;
  final String pageLabel;
  final int totalCount;
  final int visibleCount;
  final OcrItem? selectedItem;

  const _Header({
    required this.title,
    this.onBack,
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
          if (onBack != null) ...[
            IconButton(
              tooltip: 'Back',
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back),
            ),
            const SizedBox(width: 4),
          ],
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
                  title,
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
                      selected.hasConfidence
                          ? '${selected.text} - ${(selected.confidence * 100).toStringAsFixed(1)}%'
                          : selected.text,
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
  final bool canReplace;
  final bool showViewerModeTabs;
  final bool showCustomModeTab;
  final bool showProcessAction;
  final VoidCallback onReplaceImage;
  final VoidCallback onReplaceJson;
  final VoidCallback onProcessWithApi;
  final VoidCallback onClear;

  const _ViewerModeBar({
    required this.mode,
    required this.onModeSelected,
    required this.canReplace,
    required this.showViewerModeTabs,
    required this.showCustomModeTab,
    required this.showProcessAction,
    required this.onReplaceImage,
    required this.onReplaceJson,
    required this.onProcessWithApi,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          if (showViewerModeTabs || showCustomModeTab) ...[
            SegmentedButton<ViewerMode>(
              segments: [
                if (showViewerModeTabs) ...const [
                  ButtonSegment(
                    value: ViewerMode.images,
                    icon: Icon(Icons.image_outlined),
                    label: Text('PPStructure Image'),
                  ),
                  ButtonSegment(
                    value: ViewerMode.pdf,
                    icon: Icon(Icons.picture_as_pdf_outlined),
                    label: Text('PPStructure PDF'),
                  ),
                ],
                if (showCustomModeTab)
                  const ButtonSegment(
                    value: ViewerMode.imported,
                    icon: Icon(Icons.folder_open),
                    label: Text('Custom Viewer'),
                  ),
              ],
              selected: {mode},
              onSelectionChanged: (selection) =>
                  onModeSelected(selection.first),
            ),
            const SizedBox(width: 10),
          ],
          if (showProcessAction) ...[
            FilledButton.icon(
              onPressed: onProcessWithApi,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: const Text('Process via API'),
            ),
            const SizedBox(width: 10),
          ],
          IconButton.filledTonal(
            tooltip: 'Replace current image',
            onPressed: canReplace ? onReplaceImage : null,
            icon: const Icon(Icons.image_search_outlined),
          ),
          const SizedBox(width: 6),
          IconButton.filledTonal(
            tooltip: 'Replace current JSON',
            onPressed: canReplace ? onReplaceJson : null,
            icon: const Icon(Icons.description_outlined),
          ),
          const SizedBox(width: 6),
          OutlinedButton.icon(
            onPressed: onClear,
            icon: const Icon(Icons.clear_all),
            label: const Text('Clear'),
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
  final String sourceLabel;
  final OcrItem? selectedItem;
  final bool isEditing;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onStartEdit;
  final ValueChanged<String> onDraftTextChanged;
  final ValueChanged<Rect> onDraftRectChanged;
  final VoidCallback onSaveEdit;
  final VoidCallback onDeleteSelected;
  final VoidCallback onCreateField;
  final VoidCallback onCopyJson;
  final Widget child;

  const _InspectorPanel({
    required this.controller,
    required this.query,
    required this.sourceLabel,
    required this.selectedItem,
    required this.isEditing,
    required this.onQueryChanged,
    required this.onStartEdit,
    required this.onDraftTextChanged,
    required this.onDraftRectChanged,
    required this.onSaveEdit,
    required this.onDeleteSelected,
    required this.onCreateField,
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
                    const SizedBox(width: 6),
                    IconButton.filledTonal(
                      tooltip: 'Create field',
                      onPressed: onCreateField,
                      icon: const Icon(Icons.add_box_outlined),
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
                if (isEditing && selectedItem != null) ...[
                  const SizedBox(height: 12),
                  _SelectedBoxEditor(
                    item: selectedItem,
                    isEditing: isEditing,
                    onStartEdit: onStartEdit,
                    onTextChanged: onDraftTextChanged,
                    onRectChanged: onDraftRectChanged,
                    onSaveEdit: onSaveEdit,
                    onDelete: onDeleteSelected,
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
  final ValueChanged<_PdfFieldEntry> onDelete;

  const _PdfConsolidatedList({
    required this.entries,
    required this.selectedPageIndex,
    required this.selectedItemIndex,
    required this.editingPageIndex,
    required this.editingItemIndex,
    required this.onTap,
    required this.onEdit,
    required this.onSave,
    required this.onDelete,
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
                      if (item.hasConfidence) ...[
                        _ConfidenceBadge(
                          confidence: item.confidence,
                          label: '$confidence%',
                        ),
                        const SizedBox(width: 6),
                      ],
                      IconButton.filledTonal(
                        tooltip: isEditing ? 'Save field' : 'Edit field',
                        onPressed: () =>
                            isEditing ? onSave(entry) : onEdit(entry),
                        icon: Icon(
                          isEditing ? Icons.check : Icons.edit_outlined,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.filledTonal(
                        tooltip: 'Delete field',
                        onPressed: () => onDelete(entry),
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
  final VoidCallback onDelete;

  const _SelectedBoxEditor({
    required this.item,
    required this.isEditing,
    required this.onStartEdit,
    required this.onTextChanged,
    required this.onRectChanged,
    required this.onSaveEdit,
    required this.onDelete,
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
              IconButton.filledTonal(
                tooltip: 'Delete field',
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline, size: 18),
              ),
              const SizedBox(width: 8),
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

class _CoordinateField extends StatefulWidget {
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
  State<_CoordinateField> createState() => _CoordinateFieldState();
}

class _CoordinateFieldState extends State<_CoordinateField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value.toStringAsFixed(1));
    _focusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant _CoordinateField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.value - widget.value).abs() > 0.01 &&
        (!_focusNode.hasFocus || !widget.isEditing)) {
      _controller.text = widget.value.toStringAsFixed(1);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _controller,
      focusNode: _focusNode,
      readOnly: !widget.isEditing,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: widget.label,
        suffixIcon: widget.isEditing
            ? SizedBox(
                width: 40,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    InkWell(
                      onTap: () => _nudge(1),
                      child: const Icon(Icons.keyboard_arrow_up, size: 18),
                    ),
                    InkWell(
                      onTap: () => _nudge(-1),
                      child: const Icon(Icons.keyboard_arrow_down, size: 18),
                    ),
                  ],
                ),
              )
            : null,
        isDense: true,
        filled: true,
        fillColor: widget.isEditing ? Colors.white : const Color(0xFFEFF3F7),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onChanged: widget.isEditing ? _handleTextChanged : null,
    );
  }

  void _handleTextChanged(String text) {
    final parsed = double.tryParse(text.trim());
    if (parsed != null) widget.onChanged(parsed);
  }

  void _nudge(double delta) {
    final current = double.tryParse(_controller.text.trim()) ?? widget.value;
    final updated = current + delta;
    _controller.text = updated.toStringAsFixed(1);
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
    widget.onChanged(updated);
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

  _ViewerPageSpec copyWith({
    String? key,
    String? label,
    String? imageAsset,
    String? jsonAsset,
  }) {
    return _ViewerPageSpec(
      key: key ?? this.key,
      label: label ?? this.label,
      imageAsset: imageAsset ?? this.imageAsset,
      jsonAsset: jsonAsset ?? this.jsonAsset,
    );
  }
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

String _formatDuration(Duration duration) {
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

String _assetName(String path) {
  final slashIndex = path.lastIndexOf('/');
  return slashIndex == -1 ? path : path.substring(slashIndex + 1);
}
