import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/models/frame.dart';
import 'package:imprimur/models/frame_set.dart';

void main() {
  group('LengthUnit', () {
    test('converts to and from millimetres', () {
      expect(LengthUnit.inch.toMm(8), closeTo(203.2, 1e-9));
      expect(LengthUnit.cm.toMm(12.5), 125);
      expect(LengthUnit.inch.fromMm(254), closeTo(10, 1e-9));
      expect(LengthUnit.cm.fromMm(127), closeTo(12.7, 1e-9));
    });

    test('formats numbers without trailing zeros', () {
      expect(LengthUnit.inch.formatNumber(203.2), '8');
      expect(LengthUnit.inch.formatNumber(215.9), '8.5');
      expect(LengthUnit.inch.formatNumber(100), '3.94');
      expect(LengthUnit.cm.formatNumber(300), '30');
      expect(LengthUnit.cm.formatNumber(127), '12.7');
    });

    test('formats numbers with another decimal separator', () {
      expect(LengthUnit.cm.formatNumber(127, decimalSeparator: ','), '12,7');
      expect(LengthUnit.inch.formatNumber(100, decimalSeparator: ','), '3,94');
      expect(LengthUnit.cm.formatNumber(300, decimalSeparator: ','), '30');
    });

    test('reads the backend codes, defaulting to inches', () {
      expect(LengthUnit.fromCode('cm'), LengthUnit.cm);
      expect(LengthUnit.fromCode('in'), LengthUnit.inch);
      expect(LengthUnit.fromCode(null), LengthUnit.inch);
    });
  });

  group('Frame', () {
    test('fromJson/toJson round-trip', () {
      final json = {
        'id': 3,
        'name': 'Living room',
        'widthMm': 300.0,
        'heightMm': 400.0,
        'unit': 'cm',
        'setId': 2,
        'xMm': 10.0,
        'yMm': 20.5,
        'openingWidthMm': 200.0,
        'openingHeightMm': 300.0,
        'photoAssignedAt': '2026-12-02T10:00:00.000Z',
      };
      final frame = Frame.fromJson(json);

      expect(frame.id, 3);
      expect(frame.name, 'Living room');
      expect(frame.unit, LengthUnit.cm);
      expect(frame.widthMm, 300);
      expect(frame.heightMm, 400);
      expect(frame.hasPhoto, isTrue);
      expect(frame.hasOpening, isTrue);
      expect(frame.photoAspectRatio, closeTo(2 / 3, 1e-9));
      expect(frame.toJson(), json);
    });

    test('reads an unassigned frame with integer sizes', () {
      final frame = Frame.fromJson({
        'id': 1,
        'name': 'Loose',
        'widthMm': 127,
        'heightMm': 178,
        'unit': 'in',
        'setId': null,
        'xMm': null,
        'yMm': null,
      });

      expect(frame.widthMm, 127.0);
      expect(frame.setId, isNull);
      expect(frame.xMm, isNull);
      expect(frame.hasPhoto, isFalse);
    });

    test('movedTo keeps everything but the position', () {
      const frame = Frame(
        id: 1,
        name: 'A',
        widthMm: 100,
        heightMm: 200,
        unit: LengthUnit.cm,
        setId: 4,
        xMm: 0,
        yMm: 0,
        photoAssignedAt: '2026-12-02T10:00:00.000Z',
      );
      final moved = frame.movedTo(30, 40);

      expect(moved.toJson(), {...frame.toJson(), 'xMm': 30.0, 'yMm': 40.0});
    });
  });

  test('FrameDraft.toJson sends the fields the backend expects', () {
    const draft = FrameDraft(
      name: 'Hallway',
      widthMm: 203.2,
      heightMm: 254,
      unit: LengthUnit.inch,
      setId: 2,
    );

    expect(draft.toJson(), {
      'name': 'Hallway',
      'widthMm': 203.2,
      'heightMm': 254.0,
      'unit': 'in',
      'setId': 2,
      'openingWidthMm': null,
      'openingHeightMm': null,
    });
    const matted = FrameDraft(
      name: 'Matted',
      widthMm: 279.4,
      heightMm: 355.6,
      unit: LengthUnit.inch,
      openingWidthMm: 203.2,
      openingHeightMm: 254,
    );
    expect(matted.toJson(), containsPair('openingWidthMm', 203.2));
  });

  test('a frame without an opening shows its photo in the whole frame', () {
    const frame = Frame(id: 1, name: 'x', widthMm: 200, heightMm: 400);
    expect(frame.hasOpening, isFalse);
    expect(frame.photoAspectRatio, 0.5);
  });

  test('FrameSet fromJson/toJson round-trip', () {
    final set = FrameSet.fromJson({'id': 5, 'name': 'Gallery wall'});

    expect(set.id, 5);
    expect(set.toJson(), {'id': 5, 'name': 'Gallery wall'});
  });
}
