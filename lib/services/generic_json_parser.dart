import '../models/custom_json_page.dart';
import '../models/ocr_page_result.dart';
import '../models/point.dart';

OcrPageResult parseGenericOcrJson(
  Object? value, {
  required String pageName,
  List<double>? pageBox,
  bool preferPaddleResult = true,
}) {
  if (preferPaddleResult &&
      value is Map<String, dynamic> &&
      _looksLikePaddleResult(value)) {
    return OcrPageResult.fromJson(value);
  }

  final fields = <CustomJsonField>[];
  _collectBoxItems(value, [pageName], fields);

  final resolvedPageBox = pageBox ?? _pageBoxFromFields(fields);
  return CustomJsonPage(
    pageName: pageName,
    bbox: resolvedPageBox,
    fields: fields,
    sourceJson: value,
  ).toOcrPageResult();
}

bool _looksLikePaddleResult(Map<String, dynamic> value) {
  return value['bbox'] is List &&
      value['res'] is List &&
      (value['res'] as List).every((item) {
        return item is Map &&
            item['text'] != null &&
            item['text_region'] is List;
      });
}

void _collectBoxItems(
  Object? value,
  List<Object> path,
  List<CustomJsonField> fields,
) {
  if (value is Map<String, dynamic> && _looksLikePaddleResult(value)) {
    _collectPaddleResult(value, path, fields);
    return;
  }

  final parsedRegion = _tryParseRegion(value);
  if (parsedRegion != null) {
    fields.add(
      CustomJsonField(
        label: _fieldNameFromPath(path),
        textRegion: parsedRegion.region,
        sourcePath: path.skip(1).toList(),
        sourceBoxFormat: parsedRegion.format,
      ),
    );
    return;
  }

  if (value is Map) {
    for (final entry in value.entries) {
      _collectBoxItems(entry.value, [...path, entry.key], fields);
    }
    return;
  }

  if (value is List) {
    for (var index = 0; index < value.length; index++) {
      _collectBoxItems(value[index], [...path, index], fields);
    }
  }
}

void _collectPaddleResult(
  Map<String, dynamic> value,
  List<Object> path,
  List<CustomJsonField> fields,
) {
  final res = value['res'];
  if (res is! List) return;

  for (var index = 0; index < res.length; index++) {
    final item = res[index];
    if (item is! Map) continue;

    final region = _tryParseRegion(item['text_region']);
    if (region == null) continue;

    fields.add(
      CustomJsonField(
        label: item['text']?.toString() ?? 'field_${fields.length + 1}',
        textRegion: region.region,
        sourcePath: [...path.skip(1), 'res', index, 'text_region'],
        sourceBoxFormat: 'paddle_text_region',
        sourceTextPath: [...path.skip(1), 'res', index, 'text'],
      ),
    );
  }
}

_ParsedRegion? _tryParseRegion(Object? value) {
  if (value is! List) return null;

  final flat = value
      .whereType<num>()
      .map((number) => number.toDouble())
      .toList();
  if (flat.length == 4 && value.length == 4) {
    return _ParsedRegion(
      _rectToRegion(flat[0], flat[1], flat[2], flat[3]),
      'flat4',
    );
  }

  final points = <Point>[];
  for (final item in value) {
    if (item is List && item.length >= 2 && item[0] is num && item[1] is num) {
      points.add(
        Point((item[0] as num).toDouble(), (item[1] as num).toDouble()),
      );
    }
  }

  if (points.length == 2 && value.length == 2) {
    return _ParsedRegion(
      _rectToRegion(points[0].x, points[0].y, points[1].x, points[1].y),
      'points2',
    );
  }
  if (points.length == 4 && value.length == 4) {
    return _ParsedRegion(points, 'points4');
  }

  return null;
}

List<Point> _rectToRegion(double x1, double y1, double x2, double y2) {
  final left = x1 < x2 ? x1 : x2;
  final right = x1 < x2 ? x2 : x1;
  final top = y1 < y2 ? y1 : y2;
  final bottom = y1 < y2 ? y2 : y1;
  return [
    Point(left, top),
    Point(right, top),
    Point(right, bottom),
    Point(left, bottom),
  ];
}

List<double> _pageBoxFromFields(List<CustomJsonField> fields) {
  if (fields.isEmpty) return const [0, 0, 1000, 1400];

  var right = 0.0;
  var bottom = 0.0;
  for (final field in fields) {
    final xs = field.textRegion.map((point) => point.x);
    final ys = field.textRegion.map((point) => point.y);
    final rectRight = xs.reduce((a, b) => a > b ? a : b);
    final rectBottom = ys.reduce((a, b) => a > b ? a : b);
    if (rectRight > right) right = rectRight;
    if (rectBottom > bottom) bottom = rectBottom;
  }

  return [
    0,
    0,
    right <= 0 ? 1000 : right + 24,
    bottom <= 0 ? 1400 : bottom + 24,
  ];
}

String _fieldNameFromPath(List<Object> path) {
  final usefulParts = path
      .where((part) => part is! int)
      .map((part) => part.toString())
      .toList();
  if (usefulParts.isEmpty) return 'field_${path.join('_')}';
  return usefulParts.last == path.first.toString() && usefulParts.length > 1
      ? usefulParts[usefulParts.length - 2]
      : usefulParts.last;
}

class _ParsedRegion {
  final List<Point> region;
  final String format;

  const _ParsedRegion(this.region, this.format);
}
