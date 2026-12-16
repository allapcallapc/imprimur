import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/models/frame.dart';
import 'package:imprimur/models/photo_history.dart';

void main() {
  const crop = PhotoCrop(zoom: 2, x: 1, y: 0);
  Frame frame(int id, {String? assignedAt}) => Frame(
        id: id,
        name: 'Frame $id',
        widthMm: 203.2,
        heightMm: 254,
        unit: LengthUnit.inch,
        photoAssignedAt: assignedAt,
      );
  PhotoHistoryEntry entry(int id, int frameId, String from, String to) => PhotoHistoryEntry(
        id: id,
        frameId: frameId,
        assignedAt: from,
        removedAt: to,
        photoCrop: crop,
      );

  group('frameAt', () {
    final history = [
      entry(2, 1, '2026-12-05T00:00:00.000Z', '2026-12-10T00:00:00.000Z'),
      entry(1, 1, '2026-12-01T00:00:00.000Z', '2026-12-05T00:00:00.000Z'),
      entry(3, 2, '2026-12-01T00:00:00.000Z', '2026-12-20T00:00:00.000Z'),
    ];
    final now = frame(1, assignedAt: '2026-12-10T00:00:00.000Z');

    test('the current photo once it was assigned', () {
      final then = frameAt(now, history, '2026-12-12T00:00:00.000Z');
      expect(then.entry, isNull);
      expect(then.frame, same(now));
    });

    test('the past photo in the frame then, with its crop', () {
      final then = frameAt(now, history, '2026-12-07T00:00:00.000Z');
      expect(then.entry!.id, 2);
      expect(then.frame.photoAssignedAt, '2026-12-05T00:00:00.000Z');
      expect(then.frame.photoCrop, crop);
      expect(then.frame.name, 'Frame 1');
    });

    test('from its assignment (included) to its removal (excluded)', () {
      expect(frameAt(now, history, '2026-12-05T00:00:00.000Z').entry!.id, 2);
      expect(frameAt(now, history, '2026-12-04T23:59:59.999Z').entry!.id, 1);
    });

    test('no photo before any, nor from another frame', () {
      expect(frameAt(now, history, '2026-11-30T00:00:00.000Z').frame.hasPhoto, isFalse);
      expect(frameAt(frame(3), history, '2026-12-07T00:00:00.000Z').frame.hasPhoto, isFalse);
    });
  });

  test('fromJson reads an entry, with or without a crop', () {
    final e = PhotoHistoryEntry.fromJson({
      'id': 4,
      'frameId': 9,
      'assignedAt': 'a',
      'removedAt': 'b',
      'photoCrop': null,
    });
    expect((e.id, e.frameId, e.assignedAt, e.removedAt, e.photoCrop), (4, 9, 'a', 'b', null));
  });
}
