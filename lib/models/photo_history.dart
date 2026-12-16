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
