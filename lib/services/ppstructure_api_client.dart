import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/ocr_page_result.dart';
import 'local_file_picker.dart';

class PPStructureApiClient {
  final Uri processUri;
  final http.Client _client;

  PPStructureApiClient({
    String baseUrl = 'http://127.0.0.1:8000',
    http.Client? client,
  }) : processUri = Uri.parse('$baseUrl/process'),
       _client = client ?? http.Client();

  Future<PPStructureProcessResponse> processFile(LocalPickedFile file) {
    return processFiles([file]);
  }

  Future<PPStructureProcessResponse> processFiles(
    List<LocalPickedFile> files,
  ) async {
    if (files.isEmpty) {
      throw const PPStructureApiException('Select at least one file.');
    }

    final request = http.MultipartRequest('POST', processUri);
    for (final file in files) {
      request.files.add(
        http.MultipartFile.fromBytes('files', file.bytes, filename: file.name),
      );
    }

    final streamed = await _client.send(request);
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw PPStructureApiException(
        'PPStructure API failed (${response.statusCode}): ${response.body}',
      );
    }

    final decoded = json.decode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw PPStructureApiException('Unexpected PPStructure API response.');
    }
    return PPStructureProcessResponse.fromJson(decoded);
  }
}

class PPStructureProcessResponse {
  final String filename;
  final String inputType;
  final String status;
  final int pageCount;
  final int successfulPages;
  final int failedPages;
  final double? elapsedMs;
  final List<PPStructureProcessedPage> pages;

  const PPStructureProcessResponse({
    required this.filename,
    required this.inputType,
    required this.status,
    required this.pageCount,
    required this.successfulPages,
    required this.failedPages,
    this.elapsedMs,
    required this.pages,
  });

  bool get isPdf => inputType == 'pdf' || pages.length > 1;

  factory PPStructureProcessResponse.fromJson(Map<String, dynamic> json) {
    final pagesJson = json['pages'];
    if (pagesJson is! List) {
      throw PPStructureApiException('PPStructure API response has no pages.');
    }

    return PPStructureProcessResponse(
      filename: json['filename']?.toString() ?? 'upload',
      inputType: json['input_type']?.toString() ?? 'image',
      status: json['status']?.toString() ?? 'completed',
      pageCount: json['page_count'] is num
          ? (json['page_count'] as num).toInt()
          : pagesJson.length,
      successfulPages: json['successful_pages'] is num
          ? (json['successful_pages'] as num).toInt()
          : pagesJson.length,
      failedPages: json['failed_pages'] is num
          ? (json['failed_pages'] as num).toInt()
          : 0,
      elapsedMs: json['elapsed_ms'] is num
          ? (json['elapsed_ms'] as num).toDouble()
          : null,
      pages: pagesJson
          .whereType<Map<String, dynamic>>()
          .map(PPStructureProcessedPage.fromJson)
          .toList(),
    );
  }
}

class PPStructureProcessedPage {
  final int pageIndex;
  final String imageName;
  final String imageMime;
  final Uint8List imageBytes;
  final bool success;
  final String? error;
  final OcrPageResult viewerResult;
  final Object? rawResult;

  const PPStructureProcessedPage({
    required this.pageIndex,
    required this.imageName,
    required this.imageMime,
    required this.imageBytes,
    required this.success,
    this.error,
    required this.viewerResult,
    this.rawResult,
  });

  factory PPStructureProcessedPage.fromJson(Map<String, dynamic> json) {
    final viewerResult = json['viewer_result'];
    if (viewerResult is! Map<String, dynamic>) {
      throw PPStructureApiException(
        'A processed page is missing viewer_result.',
      );
    }

    return PPStructureProcessedPage(
      pageIndex: json['page_index'] is num
          ? (json['page_index'] as num).toInt()
          : 0,
      imageName: json['image_name']?.toString() ?? 'page.png',
      imageMime: json['image_mime']?.toString() ?? 'image/png',
      imageBytes: base64.decode(json['image_base64']?.toString() ?? ''),
      success: json['success'] != false,
      error: json['error']?.toString(),
      viewerResult: OcrPageResult.fromJson(viewerResult),
      rawResult: json['raw_result'],
    );
  }
}

class PPStructureApiException implements Exception {
  final String message;

  const PPStructureApiException(this.message);

  @override
  String toString() => message;
}
