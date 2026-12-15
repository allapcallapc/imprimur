import 'dart:ui';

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
        'photoCrop': {'zoom': 2.5, 'x': -0.5, 'y': 1.0},
        'blackAndWhite': true,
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
      expect(frame.photoSizeMm, const Size(200, 300));
      expect(frame.crop, const PhotoCrop(zoom: 2.5, x: -0.5, y: 1));
      expect(frame.toJson(), json);
    });

    test('an uncropped photo is centred and not zoomed; prints at the frame size without an opening', () {
      final frame = Frame.fromJson({'id': 1, 'name': 'Plain', 'widthMm': 203.2, 'heightMm': 254});
      expect(frame.photoCrop, isNull);
      expect(frame.crop, PhotoCrop.centred);
      expect(frame.photoSizeMm, const Size(203.2, 254));
      expect(frame.toJson()['photoCrop'], isNull);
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
      'blackAndWhite': null,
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

  group('PhotoCrop', () {
    const photo = Size(4000, 3000);
    const box = Size(100, 100);

    test('draws the photo just covering the box, times the zoom', () {
      expect(PhotoCrop.centred.drawnSize(photo, box).height, closeTo(100, 1e-9));
      expect(PhotoCrop.centred.drawnSize(photo, box).width, closeTo(133.33, 0.01));
      expect(const PhotoCrop(zoom: 2).drawnSize(photo, box).height, closeTo(200, 1e-9));
    });

    test('dragging moves the photo with the finger, stopped at its edges', () {
      // 33.3 px of the photo overflow the box sideways, none up and down.
      final right = PhotoCrop.centred.dragged(const Offset(100 / 6, 50), photo, box);
      expect(right.x, closeTo(-1, 1e-9)); // Its left edge now shows.
      expect(right.y, 0); // It can't move up or down.
      final far = PhotoCrop.centred.dragged(const Offset(-1000, 0), photo, box);
      expect(far.x, 1);
      expect(far.zoom, 1);
    });

    test('zooming keeps the focal point still, as far as the edges allow', () {
      const square = Size(100, 100);
      final centred = PhotoCrop.centred.zoomedTo(3, square, box);
      expect(centred, const PhotoCrop(zoom: 3));
      final corner = PhotoCrop.centred.zoomedTo(2, square, box, focal: Offset.zero);
      expect(corner.x, closeTo(-1, 1e-9));
      expect(corner.y, closeTo(-1, 1e-9));
      // Zooming back out about the same point undoes it.
      final back = corner.zoomedTo(1, square, box, focal: Offset.zero);
      expect(back.zoom, 1);
      // Zoom stays between 1 and the most allowed.
      expect(corner.zoomedTo(0.2, square, box).zoom, 1);
      expect(corner.zoomedTo(100, square, box).zoom, PhotoCrop.maxZoom);
    });

    test('zooming about a point that is not the centre', () {
      // A point a quarter across the box stays over the same spot of the
      // photo: compare where it lands before and after.
      final crop = const PhotoCrop(zoom: 1.5, x: 0.2, y: -0.4);
      const focal = Offset(25, 70);
      Offset spot(PhotoCrop c) {
        final drawn = c.drawnSize(photo, box);
        final left = (c.x + 1) / 2 * (drawn.width - box.width);
        final top = (c.y + 1) / 2 * (drawn.height - box.height);
        return Offset((left + focal.dx) / drawn.width, (top + focal.dy) / drawn.height);
      }

      final zoomed = crop.zoomedTo(2.5, photo, box, focal: focal);
      expect(spot(zoomed).dx, closeTo(spot(crop).dx, 1e-9));
      expect(spot(zoomed).dy, closeTo(spot(crop).dy, 1e-9));
    });

    test('pixels per inch of the print', () {
      // A landscape 3000 × 2400 photo in a portrait 7.5 × 9.5 in opening:
      // its 2400 px high cover 9.5 in.
      const pixels = Size(3000, 2400);
      const opening = Size(190.5, 241.3);
      expect(PhotoCrop.centred.pixelsPerInch(pixels, opening), closeTo(2400 / 9.5, 1e-9));
      expect(const PhotoCrop(zoom: 2, x: 1).pixelsPerInch(pixels, opening), closeTo(1200 / 9.5, 1e-9));
    });
  });

  test('FrameSet fromJson/toJson round-trip', () {
    final set = FrameSet.fromJson({'id': 5, 'name': 'Gallery wall'});

    expect(set.id, 5);
    // Older backends don't send blackAndWhite: colour.
    expect(set.blackAndWhite, isFalse);
    expect(set.toJson(), {'id': 5, 'name': 'Gallery wall', 'blackAndWhite': false});
    expect(FrameSet.fromJson({'id': 6, 'name': 'Grey', 'blackAndWhite': true}).blackAndWhite, isTrue);
  });

  test('a frame\'s photo is black and white as it says, else as its set', () {
    Frame frame(bool? blackAndWhite) =>
        Frame(id: 1, name: 'F', widthMm: 1, heightMm: 1, blackAndWhite: blackAndWhite);
    expect(frame(null).showsBlackAndWhite(setDefault: true), isTrue);
    expect(frame(null).showsBlackAndWhite(setDefault: false), isFalse);
    expect(frame(false).showsBlackAndWhite(setDefault: true), isFalse);
    expect(frame(true).showsBlackAndWhite(setDefault: false), isTrue);
    expect(Frame.fromJson({'id': 1, 'name': 'F', 'widthMm': 1, 'heightMm': 1}).blackAndWhite, isNull);
  });
}
