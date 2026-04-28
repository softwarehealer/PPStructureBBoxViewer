import 'ocr_item.dart';

class OcrPageResult {
  final String type;
  final List<double> bbox;
  final List<OcrItem> res;
  // final int imgIdx;
  // final double score;

  OcrPageResult({
    required this.type,
    required this.bbox,
    required this.res,
    // required this.imgIdx,
    // required this.score,
  });

  factory OcrPageResult.fromJson(Map<String, dynamic> json) {
    return OcrPageResult(
      type: json['type'],
      bbox: List<double>.from(json['bbox'].map((x) => x.toDouble())),
      res: (json['res'] as List)
          .map((e) => OcrItem.fromJson(e))
          .toList(),
      // imgIdx: json['img_idx'],
      // score: (json['score'] as num).toDouble(),
    );
  }
}