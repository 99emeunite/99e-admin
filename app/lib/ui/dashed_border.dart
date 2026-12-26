import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// A rounded outline drawn in dashes, as the rope around the unit's logo.
class DashedBorder extends OutlinedBorder {
  const DashedBorder({super.side, required this.radius});

  final double radius;

  static const _dash = 5.0;
  static const _gap = 3.0;

  RRect _rounded(Rect rect) =>
      RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_rounded(rect).deflate(side.strokeInset));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_rounded(rect));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    final line = Path()..addRRect(_rounded(rect).deflate(side.width / 2));
    final paint = side.toPaint();
    for (final metric in line.computeMetrics()) {
      // Whole dashes only, their gaps stretched to close the outline evenly.
      final count = max(1, (metric.length / (_dash + _gap)).round());
      final step = metric.length / count;
      for (var i = 0; i < count; i++) {
        canvas.drawPath(metric.extractPath(i * step, i * step + _dash), paint);
      }
    }
  }

  @override
  DashedBorder copyWith({BorderSide? side}) =>
      DashedBorder(side: side ?? this.side, radius: radius);

  @override
  ShapeBorder scale(double t) =>
      DashedBorder(side: side.scale(t), radius: radius * t);

  @override
  bool operator ==(Object other) =>
      other is DashedBorder && other.side == side && other.radius == radius;

  @override
  int get hashCode => Object.hash(side, radius);
}
