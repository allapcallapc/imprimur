import 'frame.dart';

/// A photo a frame held before its current one (see the backend's
/// 0007_photo_history migration): it was in frame [frameId] from
/// [assignedAt] (its photoAssignedAt then) until [removedAt], cropped as
/// [photoCrop] says. Both are the backend's ISO 8601 UTC timestamps, which
/// sort in time order as text.
class PhotoHistoryEntry {
  const PhotoHistoryEntry({
    required this.id,
    required this.frameId,
    required this.assignedAt,
    required this.removedAt,
    this.photoCrop,
  });

  final int id;
  final int frameId;
  final String assignedAt;
  final String removedAt;
  final PhotoCrop? photoCrop;

  factory PhotoHistoryEntry.fromJson(Map<String, dynamic> json) => PhotoHistoryEntry(
        id: (json['id'] as num).toInt(),
        frameId: (json['frameId'] as num).toInt(),
        assignedAt: json['assignedAt'] as String,
        removedAt: json['removedAt'] as String,
        photoCrop: json['photoCrop'] == null
            ? null
            : PhotoCrop.fromJson(json['photoCrop'] as Map<String, dynamic>),
      );

  /// [frame] (this entry's) as it was while it held this photo: drawn by
  /// FramePhoto with a loader that fetches it (FrameService.historyPhoto).
  Frame inFrame(Frame frame) => frame.showing(assignedAt, photoCrop);

  /// Whether this photo was in its frame at [moment] (a UTC timestamp like
  /// [assignedAt]).
  bool wasShownAt(String moment) => assignedAt.compareTo(moment) <= 0 && moment.compareTo(removedAt) < 0;
}

/// What [frame] held at [moment] (an ISO 8601 UTC timestamp), from its
/// current photo and [history] (any frames'): the frame as it was then, and
/// the history entry that photo is (null: its current photo, or none at
/// all - then the returned frame has no photo).
({Frame frame, PhotoHistoryEntry? entry}) frameAt(Frame frame, List<PhotoHistoryEntry> history, String moment) {
  final current = frame.photoAssignedAt;
  if (current != null && current.compareTo(moment) <= 0) return (frame: frame, entry: null);
  for (final entry in history) {
    if (entry.frameId == frame.id && entry.wasShownAt(moment)) return (frame: entry.inFrame(frame), entry: entry);
  }
  return (frame: frame.showing(null, null), entry: null);
}

/// What happened to one frame's photo in a [WallEvent].
enum PhotoChange { added, replaced, removed }

/// A moment a set's wall changed: one or more frames got, changed or lost a
/// photo at [moment] (an ISO 8601 UTC timestamp, the last of its changes).
class WallEvent {
  const WallEvent(this.moment, this.changes);

  final String moment;

  /// What happened, by frame id.
  final Map<int, PhotoChange> changes;

  DateTime get time => DateTime.parse(moment);
}

/// Changes this close together are one event: a photo replaced (or put
/// back) is archived and assigned by two statements, a few milliseconds
/// apart.
const _sameEvent = Duration(seconds: 2);

/// Every change to [frames]' photos that [history] and their current photos
/// record, oldest first: the timeline of the wall. The last event is the
/// wall as it is now (when there is any).
List<WallEvent> wallEvents(List<Frame> frames, List<PhotoHistoryEntry> history) {
  final ids = {for (final f in frames) f.id};
  final changes = <({String moment, int frameId, bool added})>[
    for (final f in frames)
      if (f.photoAssignedAt != null) (moment: f.photoAssignedAt!, frameId: f.id, added: true),
    for (final e in history)
      if (ids.contains(e.frameId)) ...[
        (moment: e.assignedAt, frameId: e.frameId, added: true),
        (moment: e.removedAt, frameId: e.frameId, added: false),
      ],
  ]..sort((a, b) {
      final byTime = a.moment.compareTo(b.moment);
      if (byTime != 0) return byTime;
      // At the same moment, the photo replaced leaves before the new one
      // comes (the backend archives it first).
      return a.added == b.added ? 0 : (a.added ? 1 : -1);
    });

  final events = <WallEvent>[];
  DateTime? start;
  var group = <({String moment, int frameId, bool added})>[];
  void close() {
    if (group.isEmpty) return;
    // Each frame's change, from whether it had a photo before the group
    // (its first change removes one) and after it (its last adds one).
    final first = <int, bool>{};
    final last = <int, bool>{};
    for (final c in group) {
      first.putIfAbsent(c.frameId, () => c.added);
      last[c.frameId] = c.added;
    }
    final changes = <int, PhotoChange>{};
    for (final MapEntry(key: id, value: hasAfter) in last.entries) {
      final hadBefore = !first[id]!;
      if (hasAfter) {
        changes[id] = hadBefore ? PhotoChange.replaced : PhotoChange.added;
      } else if (hadBefore) {
        changes[id] = PhotoChange.removed;
      } // Else added and removed again at once: no change to show.
    }
    if (changes.isNotEmpty) events.add(WallEvent(group.last.moment, changes));
    group = [];
  }

  for (final change in changes) {
    final time = DateTime.parse(change.moment);
    if (start == null || time.difference(start) > _sameEvent) {
      close();
      start = time;
    }
    group.add(change);
  }
  close();
  return events;
}

/// The half year [time] is in, as its first day (Jan 1 or Jul 1, local).
DateTime semesterOf(DateTime time) {
  final local = time.toLocal();
  return DateTime(local.year, local.month <= 6 ? 1 : 7);
}
