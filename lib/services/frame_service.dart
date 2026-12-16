import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/frame.dart';
import '../models/frame_set.dart';
import '../models/photo_history.dart';
import 'backend_connection.dart';

/// Which request a [FrameServiceException] came from - so the app can say
/// what failed in the user's language (see lib/l10n/l10n.dart).
enum FrameRequest {
  loadFrames('Could not load frames.'),
  addFrame('Could not add the frame.'),
  saveFrame('Could not save the frame.'),
  deleteFrame('Could not delete the frame.'),
  savePhoto('Could not save the photo.'),
  removePhoto('Could not remove the photo.'),
  loadPhoto('Could not load the photo.'),
  saveCrop('Could not save the crop.'),
  loadHistory('Could not load the photo history.'),
  putBackPhoto('Could not put the photo back.'),
  deleteHistoryPhoto('Could not delete the photo from the history.'),
  loadSets('Could not load sets.'),
  addSet('Could not add the set.'),
  renameSet('Could not rename the set.'),
  saveSet('Could not save the set.'),
  deleteSet('Could not delete the set.');

  const FrameRequest(this.failureMessage);

  /// What failed, in English (for logs and [FrameServiceException.message]).
  final String failureMessage;
}

/// Thrown when the backend answers with a non-success status.
class FrameServiceException implements Exception {
  const FrameServiceException(
    this.message,
    this.statusCode, {
    required this.request,
    this.code,
  });

  /// The backend's English error text, or [request]'s when it gave none.
  final String message;
  final int statusCode;
  final FrameRequest request;

  /// The backend's stable name for the error (e.g. "photo_heic"), on the
  /// errors a user can hit - see backend/src/index.ts.
  final String? code;

  @override
  String toString() => '$message (HTTP $statusCode)';
}

/// The only place in the app that makes data requests - every call is a
/// REST request to the Imprimur backend Worker (see backend/src/index.ts),
/// using the URL + passphrase held by [BackendConnection].
class FrameService {
  /// Largest photo the backend accepts (see backend/src/index.ts).
  static const maxPhotoBytes = 25 * 1024 * 1024;

  FrameService({
    required BackendConnection connection,
    http.Client? httpClient,
    this.photoCacheBytes = 64 * 1024 * 1024,
  })  : _connection = connection,
        _httpClient = httpClient ?? http.Client();

  final BackendConnection _connection;
  final http.Client _httpClient;

  /// About how many bytes of downloaded photos [photo] keeps, least
  /// recently used dropped first. Photos are full resolution (several MB
  /// each), so keeping them all would grow without bound. A photo on
  /// screen stays in memory through its widget even once dropped here.
  final int photoCacheBytes;

  /// Downloaded (or just uploaded) photos, least recently used first: each
  /// frame's current photo by [_frameKey], tagged with the frame's
  /// photoAssignedAt so a replaced photo is downloaded again, and past
  /// photos by [_historyKey] (they never change).
  final _photos = <String, _CachedPhoto>{};

  static String _frameKey(int frameId) => 'frame:$frameId';
  static String _historyKey(int entryId) => 'history:$entryId';

  Uri _uri(String path) => Uri.parse('${_connection.url}$path');

  // --- Frames ---------------------------------------------------------------

  Future<List<Frame>> listFrames() async {
    final response = await _httpClient.get(
      _uri('/frames'),
      headers: _connection.authHeaders,
    );
    _check(response, 200, FrameRequest.loadFrames);
    final list = jsonDecode(response.body) as List<dynamic>;
    return list.map((e) => Frame.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Creates a frame. If it's in a set, the backend places it to the right
  /// of that set's other frames.
  Future<Frame> addFrame(FrameDraft draft) async {
    final response = await _httpClient.post(
      _uri('/frames'),
      headers: _connection.authHeaders,
      body: jsonEncode(draft.toJson()),
    );
    _check(response, 201, FrameRequest.addFrame);
    return Frame.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// Saves the dialog's fields (name, size, unit, set) on frame [id].
  Future<Frame> updateFrame(int id, FrameDraft draft) =>
      _patchFrame(id, draft.toJson());

  /// Moves frame [id] to ([xMm], [yMm]) inside its set.
  Future<Frame> moveFrame(int id, double xMm, double yMm) =>
      _patchFrame(id, {'xMm': xMm, 'yMm': yMm});

  /// Puts frame [id] in set [setId] (placed by the backend), or takes it out
  /// of its set when [setId] is null.
  Future<Frame> assignFrame(int id, int? setId) =>
      _patchFrame(id, {'setId': setId});

  /// Crops [frame]'s photo with [crop], or back to the default (centred,
  /// not zoomed) when [crop] is null. Refused (code photo_changed) if the
  /// frame has another photo than [frame]'s by then.
  Future<Frame> cropPhoto(Frame frame, PhotoCrop? crop) => _patchFrame(
        frame.id,
        {'photoCrop': crop?.toJson(), 'photoAssignedAt': frame.photoAssignedAt},
        request: FrameRequest.saveCrop,
      );

  Future<Frame> _patchFrame(
    int id,
    Map<String, dynamic> changes, {
    FrameRequest request = FrameRequest.saveFrame,
  }) async {
    final response = await _httpClient.patch(
      _uri('/frames/$id'),
      headers: _connection.authHeaders,
      body: jsonEncode(changes),
    );
    _check(response, 200, request);
    return Frame.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> deleteFrame(int id) async {
    final response = await _httpClient.delete(
      _uri('/frames/$id'),
      headers: _connection.authHeaders,
    );
    _check(response, 204, FrameRequest.deleteFrame);
    _photos.remove(_frameKey(id));
    // Its history went with it.
    _photos.removeWhere((key, photo) => photo.frameId == id);
  }

  // --- Photos ---------------------------------------------------------------

  /// Assigns the image [bytes] (JPEG, PNG or WebP, straight from the
  /// gallery) to frame [id], replacing its photo. Returns the updated frame.
  Future<Frame> setPhoto(int id, Uint8List bytes) async {
    if (bytes.length > maxPhotoBytes) {
      throw FrameServiceException(
        'The photo must be at most ${maxPhotoBytes ~/ (1024 * 1024)} MB.',
        413,
        request: FrameRequest.savePhoto,
        code: 'photo_too_large',
      );
    }
    final response = await _httpClient.put(
      _uri('/frames/$id/photo'),
      headers: {
        ..._connection.authHeaders,
        // The backend reads the image type from the bytes themselves.
        'Content-Type': 'application/octet-stream',
      },
      body: bytes,
    );
    _check(response, 200, FrameRequest.savePhoto);
    final frame = Frame.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    // No need to download what was just uploaded.
    _keepPhoto(frame, Future.value((bytes: bytes, assignedAt: frame.photoAssignedAt!)), bytes.length);
    return frame;
  }

  /// Takes the photo out of frame [id]. Returns the updated frame.
  Future<Frame> removePhoto(int id) async {
    final response = await _httpClient.delete(
      _uri('/frames/$id/photo'),
      headers: _connection.authHeaders,
    );
    _check(response, 200, FrameRequest.removePhoto);
    _photos.remove(_frameKey(id));
    return Frame.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// [frame]'s photo (it must have one): its bytes, and which photo they
  /// are - the backend always sends the frame's current photo, which is
  /// newer than [frame]'s if [frame] is out of date. Downloaded once per
  /// photo: asking again returns the same future, until the frame gets
  /// another photo or the photo is dropped from the cache (see
  /// [photoCacheBytes]). A failed download is retried on the next call -
  /// FramePhoto calls this once per photo, not on every rebuild.
  Future<PhotoData> photo(Frame frame) {
    final assignedAt = frame.photoAssignedAt;
    if (assignedAt == null) {
      throw ArgumentError('Frame ${frame.id} has no photo.');
    }
    final id = _frameKey(frame.id);
    final cached = _photos.remove(id);
    // A cached photo newer than asked for (photoAssignedAt timestamps sort
    // in time order) is what downloading again would return anyway.
    if (cached != null && cached.assignedAt.compareTo(assignedAt) >= 0) {
      _photos[id] = cached; // Now the most recently used.
      return cached.bytes;
    }
    late final _CachedPhoto entry;
    final bytes = _downloadPhoto(frame.id).then(
      (d) {
        if (identical(_photos[id], entry)) {
          // The backend sends the frame's current photo: if [frame] was
          // out of date, that's a newer one than asked for - file it under
          // the version it is, so the next request for that version finds
          // it.
          if (d.assignedAt != null) entry.assignedAt = d.assignedAt!;
          entry.size = d.bytes.length;
          _evictPhotos(keep: id);
        }
        return (bytes: d.bytes, assignedAt: d.assignedAt ?? assignedAt);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_photos[id], entry)) _photos.remove(id);
        Error.throwWithStackTrace(error, stackTrace);
      },
    );
    entry = _CachedPhoto(assignedAt, bytes, frameId: frame.id);
    _photos[id] = entry;
    return entry.bytes;
  }

  /// Caches [bytes] as [frame]'s current photo, so it isn't downloaded.
  void _keepPhoto(Frame frame, Future<PhotoData> bytes, int size) {
    final key = _frameKey(frame.id);
    _photos.remove(key);
    _photos[key] = _CachedPhoto(frame.photoAssignedAt!, bytes, frameId: frame.id)..size = size;
    _evictPhotos(keep: key);
  }

  /// Drops the least recently used downloaded photos until the cache fits
  /// [photoCacheBytes], never [keep] (the photo just added) nor a photo
  /// still downloading.
  void _evictPhotos({required String keep}) {
    var total = _photos.values.fold(0, (sum, p) => sum + p.size);
    for (final id in _photos.keys.toList()) {
      if (total <= photoCacheBytes) return;
      final size = _photos[id]!.size;
      if (id == keep || size == 0) continue;
      _photos.remove(id);
      total -= size;
    }
  }

  /// Frame [id]'s current photo, and which one it is (its photoAssignedAt,
  /// from the X-Photo-Assigned-At header; null if the backend didn't say).
  Future<({Uint8List bytes, String? assignedAt})> _downloadPhoto(int id) async {
    final response = await _httpClient.get(
      _uri('/frames/$id/photo'),
      headers: _connection.authHeaders,
    );
    _check(response, 200, FrameRequest.loadPhoto);
    final assignedAt = response.headers['x-photo-assigned-at'];
    return (
      bytes: response.bodyBytes,
      assignedAt: assignedAt == null || assignedAt.isEmpty ? null : assignedAt,
    );
  }

  // --- Photo history --------------------------------------------------------

  /// The photos frame [frameId] held before its current one - or, with
  /// [setId], that every frame now in that set did - most recently removed
  /// first. Give one of the two.
  Future<List<PhotoHistoryEntry>> photoHistory({int? frameId, int? setId}) async {
    assert((frameId == null) != (setId == null), 'Give frameId or setId.');
    final query = frameId != null ? 'frameId=$frameId' : 'setId=$setId';
    final response = await _httpClient.get(
      _uri('/photo-history?$query'),
      headers: _connection.authHeaders,
    );
    _check(response, 200, FrameRequest.loadHistory);
    final list = jsonDecode(response.body) as List<dynamic>;
    return list.map((e) => PhotoHistoryEntry.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// A past photo, as [PhotoData] labelled with its [PhotoHistoryEntry.assignedAt]
  /// - what FramePhoto expects for [PhotoHistoryEntry.inFrame]'s frame.
  /// Downloaded once (it never changes), kept with the frames' photos (see
  /// [photoCacheBytes]); a failed download is retried on the next call.
  Future<PhotoData> historyPhoto(PhotoHistoryEntry entry) {
    final key = _historyKey(entry.id);
    final cached = _photos.remove(key);
    if (cached != null) {
      _photos[key] = cached; // Now the most recently used.
      return cached.bytes;
    }
    late final _CachedPhoto photo;
    final bytes = () async {
      final response = await _httpClient.get(
        _uri('/photo-history/${entry.id}/photo'),
        headers: _connection.authHeaders,
      );
      _check(response, 200, FrameRequest.loadPhoto);
      return (bytes: response.bodyBytes, assignedAt: entry.assignedAt);
    }()
        .then(
      (d) {
        if (identical(_photos[key], photo)) {
          photo.size = d.bytes.length;
          _evictPhotos(keep: key);
        }
        return d;
      },
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_photos[key], photo)) _photos.remove(key);
        Error.throwWithStackTrace(error, stackTrace);
      },
    );
    photo = _CachedPhoto(entry.assignedAt, bytes, frameId: entry.frameId);
    _photos[key] = photo;
    return bytes;
  }

  /// Puts [entry]'s photo back in its frame, with its crop; the frame's
  /// current photo moves into the history. Returns the updated frame.
  Future<Frame> putBackPhoto(PhotoHistoryEntry entry) async {
    final response = await _httpClient.post(
      _uri('/photo-history/${entry.id}/restore'),
      headers: _connection.authHeaders,
    );
    _check(response, 200, FrameRequest.putBackPhoto);
    final frame = Frame.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    // The same image: no need to download it again as the frame's photo.
    final past = _photos[_historyKey(entry.id)];
    final assignedAt = frame.photoAssignedAt;
    if (past != null && past.size > 0 && assignedAt != null) {
      _keepPhoto(frame, past.bytes.then((d) => (bytes: d.bytes, assignedAt: assignedAt)), past.size);
    } else {
      _photos.remove(_frameKey(frame.id));
    }
    return frame;
  }

  /// Deletes [entry] from the history for good, its image too.
  Future<void> deleteHistoryPhoto(PhotoHistoryEntry entry) async {
    final response = await _httpClient.delete(
      _uri('/photo-history/${entry.id}'),
      headers: _connection.authHeaders,
    );
    _check(response, 204, FrameRequest.deleteHistoryPhoto);
    _photos.remove(_historyKey(entry.id));
  }

  // --- Sets -----------------------------------------------------------------

  Future<List<FrameSet>> listSets() async {
    final response = await _httpClient.get(
      _uri('/sets'),
      headers: _connection.authHeaders,
    );
    _check(response, 200, FrameRequest.loadSets);
    final list = jsonDecode(response.body) as List<dynamic>;
    return list.map((e) => FrameSet.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<FrameSet> addSet(String name) async {
    final response = await _httpClient.post(
      _uri('/sets'),
      headers: _connection.authHeaders,
      body: jsonEncode({'name': name}),
    );
    _check(response, 201, FrameRequest.addSet);
    return FrameSet.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<FrameSet> renameSet(int id, String name) async {
    final response = await _httpClient.patch(
      _uri('/sets/$id'),
      headers: _connection.authHeaders,
      body: jsonEncode({'name': name}),
    );
    _check(response, 200, FrameRequest.renameSet);
    return FrameSet.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// Makes set [id]'s photos black and white by default, or colour.
  Future<FrameSet> setBlackAndWhite(int id, bool blackAndWhite) async {
    final response = await _httpClient.patch(
      _uri('/sets/$id'),
      headers: _connection.authHeaders,
      body: jsonEncode({'blackAndWhite': blackAndWhite}),
    );
    _check(response, 200, FrameRequest.saveSet);
    return FrameSet.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// Deletes set [id]. Its frames are kept, without a set.
  Future<void> deleteSet(int id) async {
    final response = await _httpClient.delete(
      _uri('/sets/$id'),
      headers: _connection.authHeaders,
    );
    _check(response, 204, FrameRequest.deleteSet);
  }

  // --- Helpers --------------------------------------------------------------

  /// Throws unless [response] has the [expected] status. The backend's
  /// errors are `{ error, code? }` (see backend/src/index.ts).
  static void _check(http.Response response, int expected, FrameRequest request) {
    if (response.statusCode == expected) return;
    String? message;
    String? code;
    try {
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic>) {
        if (body['error'] is String) message = body['error'] as String;
        if (body['code'] is String) code = body['code'] as String;
      }
    } catch (_) {
      // Not JSON - say what failed instead.
    }
    throw FrameServiceException(
      message ?? request.failureMessage,
      response.statusCode,
      request: request,
      code: code,
    );
  }
}

class _CachedPhoto {
  _CachedPhoto(this.assignedAt, this.bytes, {required this.frameId});

  /// Which photo this is: the frame's photoAssignedAt (then, for a past
  /// photo).
  String assignedAt;

  /// The frame it's (or was) in.
  final int frameId;
  final Future<PhotoData> bytes;

  /// Bytes held once downloaded; 0 while downloading.
  int size = 0;
}
