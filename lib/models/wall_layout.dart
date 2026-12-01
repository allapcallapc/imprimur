import 'dart:math' as math;

import 'frame.dart';

/// Pure layout maths for drawing a set of frames to scale and snapping a
/// dragged frame into place - kept out of the widgets so it's easy to test.
class WallLayout {
  const WallLayout._();

  /// Empty space kept around the frames, so there's room to drag one
  /// outwards.
  static const marginMm = 150.0;

  /// The smallest wall drawn, so a set with one small frame doesn't fill
  /// the whole screen.
  static const minExtentMm = 600.0;

  /// Size of the area to draw for [frames] (only those with a position
  /// count), in millimetres from the set's top-left corner.
  static ({double widthMm, double heightMm}) bounds(Iterable<Frame> frames) {
    var right = 0.0;
    var bottom = 0.0;
    for (final frame in frames) {
      final x = frame.xMm;
      final y = frame.yMm;
      if (x == null || y == null) continue;
      right = math.max(right, x + frame.widthMm);
      bottom = math.max(bottom, y + frame.heightMm);
    }
    return (
      widthMm: math.max(minExtentMm, right + marginMm),
      heightMm: math.max(minExtentMm, bottom + marginMm),
    );
  }

  /// Grid a frame snaps to when no other frame's edge is close: a quarter
  /// inch for frames measured in inches, half a centimetre otherwise.
  static double gridMm(LengthUnit unit) =>
      unit == LengthUnit.inch ? 6.35 : 5.0;

  /// Where [moving] should land when dropped at ([xMm], [yMm]): each axis
  /// lines up with the nearest edge or centre of another frame (or the
  /// set's top/left side) within [thresholdMm], otherwise snaps to the
  /// [gridMm] grid. Never negative.
  static ({double xMm, double yMm}) snap({
    required Frame moving,
    required double xMm,
    required double yMm,
    required Iterable<Frame> others,
    required double thresholdMm,
  }) {
    final placed = others.where(
      (f) => f.id != moving.id && f.xMm != null && f.yMm != null,
    );
    final grid = gridMm(moving.unit);
    final x = _snapAxis(
      start: xMm,
      size: moving.widthMm,
      targets: [
        0,
        for (final f in placed) ...[f.xMm!, f.xMm! + f.widthMm, f.xMm! + f.widthMm / 2],
      ],
      thresholdMm: thresholdMm,
      gridMm: grid,
    );
    final y = _snapAxis(
      start: yMm,
      size: moving.heightMm,
      targets: [
        0,
        for (final f in placed) ...[f.yMm!, f.yMm! + f.heightMm, f.yMm! + f.heightMm / 2],
      ],
      thresholdMm: thresholdMm,
      gridMm: grid,
    );
    return (xMm: x, yMm: y);
  }

  static double _snapAxis({
    required double start,
    required double size,
    required List<double> targets,
    required double thresholdMm,
    required double gridMm,
  }) {
    // The moving frame's own start, end and centre, as offsets from start.
    const anchors = [0.0, 1.0, 0.5];
    double? bestDelta;
    for (final anchor in anchors) {
      final point = start + size * anchor;
      for (final target in targets) {
        final delta = target - point;
        if (delta.abs() <= thresholdMm &&
            (bestDelta == null || delta.abs() < bestDelta.abs())) {
          bestDelta = delta;
        }
      }
    }
    final snapped = bestDelta != null
        ? start + bestDelta
        : (start / gridMm).round() * gridMm;
    return math.max(0.0, snapped);
  }
}
