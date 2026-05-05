import 'ocr_item.dart';

class OcrPageResult {
  final String type;
  final List<double> bbox;
  final List<OcrItem> res;
  final int? imgIdx;
  final double? score;
  final Object? sourceJson;

  OcrPageResult({
    required this.type,
    required this.bbox,
    required this.res,
    this.imgIdx,
    this.score,
    this.sourceJson,
  });

  factory OcrPageResult.fromJson(Map<String, dynamic> json) {
    return OcrPageResult(
      type: json['type'],
      bbox: List<double>.from(json['bbox'].map((x) => x.toDouble())),
      res: (json['res'] as List).map((e) => OcrItem.fromJson(e)).toList(),
      imgIdx: json['img_idx'] as int?,
      score: json['score'] == null ? null : (json['score'] as num).toDouble(),
    );
  }

  OcrPageResult copyWith({
    String? type,
    List<double>? bbox,
    List<OcrItem>? res,
    int? imgIdx,
    double? score,
    Object? sourceJson,
  }) {
    return OcrPageResult(
      type: type ?? this.type,
      bbox: bbox ?? this.bbox,
      res: res ?? this.res,
      imgIdx: imgIdx ?? this.imgIdx,
      score: score ?? this.score,
      sourceJson: sourceJson ?? this.sourceJson,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'type': type,
      'bbox': bbox,
      'res': res.map((item) => item.toJson()).toList(),
      if (imgIdx != null) 'img_idx': imgIdx,
      if (score != null) 'score': score,
    };
  }
}
