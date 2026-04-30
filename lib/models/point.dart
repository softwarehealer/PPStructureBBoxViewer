class Point {
  final double x;
  final double y;

  Point(this.x, this.y);

  factory Point.fromJson(List<dynamic> json) {
    return Point((json[0] as num).toDouble(), (json[1] as num).toDouble());
  }

  List<double> toJson() => [x, y];
}
