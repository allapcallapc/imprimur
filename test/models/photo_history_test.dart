import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/l10n/l10n.dart';
import 'package:intl/date_symbol_data_local.dart';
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

  group('wallEvents', () {
    test('every change in order, a replacement as one event', () {
      final frames = [frame(1, assignedAt: '2026-12-10T00:00:00.004Z'), frame(2, assignedAt: '2026-12-01T00:00:00.000Z')];
      final history = [
        // Archived a few milliseconds before the new photo was assigned.
        entry(1, 1, '2026-06-01T00:00:00.000Z', '2026-12-10T00:00:00.001Z'),
        entry(2, 2, '2026-07-01T00:00:00.000Z', '2026-08-01T00:00:00.000Z'),
        // Not a frame of this set.
        entry(3, 9, '2026-07-15T00:00:00.000Z', '2026-07-20T00:00:00.000Z'),
      ];

      final events = wallEvents(frames, history);

      expect([for (final e in events) e.moment], [
        '2026-06-01T00:00:00.000Z',
        '2026-07-01T00:00:00.000Z',
        '2026-08-01T00:00:00.000Z',
        '2026-12-01T00:00:00.000Z',
        '2026-12-10T00:00:00.004Z',
      ]);
      expect([for (final e in events) e.changes], [
        {1: PhotoChange.added},
        {2: PhotoChange.added},
        {2: PhotoChange.removed},
        {2: PhotoChange.added},
        {1: PhotoChange.replaced},
      ]);
      // The wall right after the replacement shows the new photo.
      expect(frameAt(frames[0], history, events.last.moment).entry, isNull);
      expect(frameAt(frames[0], history, events[3].moment).entry!.id, 1);
    });

    test('a photo added and removed at once is no change; removed after a replacement is removed', () {
      final history = [
        entry(1, 1, '2026-12-01T00:00:00.000Z', '2026-12-01T00:00:01.000Z'),
        entry(2, 2, '2026-11-01T00:00:00.000Z', '2026-12-01T00:00:00.000Z'),
        entry(3, 2, '2026-12-01T00:00:00.000Z', '2026-12-01T00:00:01.500Z'),
      ];
      final events = wallEvents([frame(1), frame(2)], history);
      expect([for (final e in events) e.changes], [
        {2: PhotoChange.added},
        {2: PhotoChange.removed},
      ]);
    });

    test('nothing without photos', () {
      expect(wallEvents([frame(1)], const []), isEmpty);
    });
  });

  test('semesterOf is the half year\'s first day', () {
    expect(semesterOf(DateTime(2026, 6, 30, 23)), DateTime(2026));
    expect(semesterOf(DateTime(2026, 7, 1)), DateTime(2026, 7));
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

  test('half years and changes, in English and French', () async {
    await initializeDateFormatting('fr');
    final en = lookupAppLocalizations(const Locale('en'));
    final fr = lookupAppLocalizations(const Locale('fr'));
    expect(en.semesterLabel(DateTime(2026, 7)), 'Jul–Dec 2026');
    expect(fr.semesterLabel(DateTime(2027)), 'janv.–juin 2027');
    expect(fr.photoChange(PhotoChange.replaced, 'Cuisine'), 'Cuisine : photo remplacée');
    expect(fr.shortDate(DateTime(2026, 12, 15)), '15 déc.');
  });
}
