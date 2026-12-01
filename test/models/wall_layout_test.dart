import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/models/frame.dart';
import 'package:imprimur/models/wall_layout.dart';

Frame frame(
  int id, {
  double w = 200,
  double h = 300,
  double? x,
  double? y,
  LengthUnit unit = LengthUnit.cm,
}) =>
    Frame(id: id, name: 'F$id', widthMm: w, heightMm: h, unit: unit, setId: 1, xMm: x, yMm: y);

void main() {
  group('bounds', () {
    test('is at least the minimum extent', () {
      expect(WallLayout.bounds(const []), (widthMm: 600.0, heightMm: 600.0));
      expect(WallLayout.bounds([frame(1, x: 0, y: 0)]), (widthMm: 600.0, heightMm: 600.0));
    });

    test('covers the frames plus a margin, ignoring unplaced ones', () {
      final bounds = WallLayout.bounds([
        frame(1, x: 0, y: 0),
        frame(2, w: 400, h: 500, x: 600, y: 200),
        frame(3, w: 5000, h: 5000),
      ]);

      expect(bounds, (widthMm: 1150.0, heightMm: 850.0));
    });
  });

  group('snap', () {
    test('lines the left edge up with another frame', () {
      final other = frame(2, x: 400, y: 0);
      final result = WallLayout.snap(
        moving: frame(1, x: 0, y: 0),
        xMm: 404,
        yMm: 500,
        others: [other],
        thresholdMm: 10,
      );

      expect(result.xMm, 400);
    });

    test('lines the right edge up with another frame\'s left edge', () {
      final other = frame(2, x: 500, y: 0);
      final result = WallLayout.snap(
        moving: frame(1, w: 200),
        xMm: 297,
        yMm: 700,
        others: [other],
        thresholdMm: 10,
      );

      expect(result.xMm, 300);
    });

    test('centres on another frame', () {
      final other = frame(2, w: 400, x: 100, y: 0);
      final result = WallLayout.snap(
        moving: frame(1, w: 200, h: 100),
        xMm: 205,
        yMm: 1000,
        others: [other],
        thresholdMm: 10,
      );

      expect(result.xMm, 200);
    });

    test('falls back to the grid: half a centimetre or a quarter inch', () {
      final cm = WallLayout.snap(
        moving: frame(1),
        xMm: 123,
        yMm: 456,
        others: const [],
        thresholdMm: 1,
      );
      expect(cm, (xMm: 125.0, yMm: 455.0));

      final inches = WallLayout.snap(
        moving: frame(1, unit: LengthUnit.inch),
        xMm: 100,
        yMm: 200,
        others: const [],
        thresholdMm: 1,
      );
      expect(inches.xMm, closeTo(101.6, 1e-9));
      expect(inches.yMm, closeTo(196.85, 1e-9));
    });

    test('ignores itself and unplaced frames, and never goes negative', () {
      final moving = frame(1, x: 50, y: 50);
      final result = WallLayout.snap(
        moving: moving,
        xMm: 3,
        yMm: 52,
        others: [moving, frame(2, x: null, y: null)],
        thresholdMm: 5,
      );

      expect(result.xMm, 0);
      expect(result.yMm, 50);
    });
  });

  test('grid sizes', () {
    expect(WallLayout.gridMm(LengthUnit.inch), 6.35);
    expect(WallLayout.gridMm(LengthUnit.cm), 5);
  });
}
