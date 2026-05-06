import 'ocr_item.dart';
import 'ocr_page_result.dart';
import 'point.dart';

class CustomJsonField {
  final String label;
  final List<Point> textRegion;
  final List<Object> sourcePath;
  final String sourceBoxFormat;
  final List<Object>? sourceTextPath;

  const CustomJsonField({
    required this.label,
    required this.textRegion,
    required this.sourcePath,
    required this.sourceBoxFormat,
    this.sourceTextPath,
  });

  OcrItem toOcrItem() {
    return OcrItem(
      text: label,
      confidence: 1,
      hasConfidence: false,
      textRegion: textRegion,
      sourcePath: sourcePath,
      sourceBoxFormat: sourceBoxFormat,
      sourceTextPath: sourceTextPath,
    );
  }
}

class CustomJsonPage {
  final String pageName;
  final List<double> bbox;
  final List<CustomJsonField> fields;
  final Object? sourceJson;

  const CustomJsonPage({
    required this.pageName,
    required this.bbox,
    required this.fields,
    required this.sourceJson,
  });

  OcrPageResult toOcrPageResult() {
    return OcrPageResult(
      type: 'generic',
      bbox: bbox,
      res: fields.map((field) => field.toOcrItem()).toList(),
      sourceJson: sourceJson,
    );
  }
}
