import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/frame.dart';
import '../models/frame_set.dart';
import 'backend_connection.dart';

/// Thrown when the backend answers with a non-success status.
class FrameServiceException implements Exception {
  const FrameServiceException(this.message, this.statusCode);

  final String message;
  final int statusCode;

  @override
  String toString() => '$message (HTTP $statusCode)';
}

/// The only place in the app that makes data requests - every call is a
/// REST request to the Imprimur backend Worker (see backend/src/index.ts),
/// using the URL + passphrase held by [BackendConnection].
class FrameService {
  /// Largest photo the backend accepts (see backend/src/index.ts).
  static const maxPhotoBytes = 25 * 1024 * 1024;

  FrameService({required BackendConnection connection, http.Client? httpClient})
      : _connection = connection,
        _httpClient = httpClient ?? http.Client();

  final BackendConnection _connection;
  final http.Client _httpClient;

  /// Downloaded photos, by frame id, tagged with the frame's
  /// photoAssignedAt so a replaced photo is downloaded again.
  final _photos = <int, ({String assignedAt, Future<Uint8List> bytes})>{};

  Uri _uri(String path) => Uri.parse('${_connection.url}$path');

  // --- Frames ---------------------------------------------------------------

  Future<List<Frame>> listFrames() async {
    final response = await _httpClient.get(
      _uri('/frames'),
      headers: _connection.authHeaders,
    );
    _check(response, 200, 'Could not load frames.');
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
    _check(response, 201, 'Could not add the frame.');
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

  Future<Frame> _patchFrame(int id, Map<String, dynamic> changes) async {
    final response = await _httpClient.patch(
      _uri('/frames/$id'),
      headers: _connection.authHeaders,
      body: jsonEncode(changes),
    );
    _check(response, 200, 'Could not save the frame.');
    return Frame.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> deleteFrame(int id) async {
    final response = await _httpClient.delete(
      _uri('/frames/$id'),
      headers: _connection.authHeaders,
    );
    _check(response, 204, 'Could not delete the frame.');
  }

  // --- Photos ---------------------------------------------------------------

  /// Assigns the image [bytes] (JPEG, PNG, WebP or HEIC, straight from the
  /// gallery) to frame [id], replacing its photo. Returns the updated frame.
  Future<Frame> setPhoto(int id, Uint8List bytes) async {
    if (bytes.length > maxPhotoBytes) {
      throw const FrameServiceException('The photo must be at most 25 MB.', 413);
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
    _check(response, 200, 'Could not save the photo.');
    final frame = Frame.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    // No need to download what was just uploaded.
    _photos[id] = (assignedAt: frame.photoAssignedAt!, bytes: Future.value(bytes));
    return frame;
  }

  /// Takes the photo out of frame [id]. Returns the updated frame.
  Future<Frame> removePhoto(int id) async {
    final response = await _httpClient.delete(
      _uri('/frames/$id/photo'),
      headers: _connection.authHeaders,
    );
    _check(response, 200, 'Could not remove the photo.');
    _photos.remove(id);
    return Frame.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// The image bytes of [frame]'s photo (it must have one). Downloaded once
  /// per photo: asking again returns the same future, until the frame gets
  /// another photo. A failed download is retried on the next call.
  Future<Uint8List> photo(Frame frame) {
    final assignedAt = frame.photoAssignedAt;
    if (assignedAt == null) {
      throw ArgumentError('Frame ${frame.id} has no photo.');
    }
    final cached = _photos[frame.id];
    if (cached != null && cached.assignedAt == assignedAt) return cached.bytes;
    final bytes = _downloadPhoto(frame.id);
    _photos[frame.id] = (assignedAt: assignedAt, bytes: bytes);
    bytes.then<void>((_) {}, onError: (Object _) {
      if (identical(_photos[frame.id]?.bytes, bytes)) _photos.remove(frame.id);
    });
    return bytes;
  }

  Future<Uint8List> _downloadPhoto(int id) async {
    final response = await _httpClient.get(
      _uri('/frames/$id/photo'),
      headers: _connection.authHeaders,
    );
    _check(response, 200, 'Could not load the photo.');
    return response.bodyBytes;
  }

  // --- Sets -----------------------------------------------------------------

  Future<List<FrameSet>> listSets() async {
    final response = await _httpClient.get(
      _uri('/sets'),
      headers: _connection.authHeaders,
    );
    _check(response, 200, 'Could not load sets.');
    final list = jsonDecode(response.body) as List<dynamic>;
    return list.map((e) => FrameSet.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<FrameSet> addSet(String name) async {
    final response = await _httpClient.post(
      _uri('/sets'),
      headers: _connection.authHeaders,
      body: jsonEncode({'name': name}),
    );
    _check(response, 201, 'Could not add the set.');
    return FrameSet.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<FrameSet> renameSet(int id, String name) async {
    final response = await _httpClient.patch(
      _uri('/sets/$id'),
      headers: _connection.authHeaders,
      body: jsonEncode({'name': name}),
    );
    _check(response, 200, 'Could not rename the set.');
    return FrameSet.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// Deletes set [id]. Its frames are kept, without a set.
  Future<void> deleteSet(int id) async {
    final response = await _httpClient.delete(
      _uri('/sets/$id'),
      headers: _connection.authHeaders,
    );
    _check(response, 204, 'Could not delete the set.');
  }

  // --- Helpers --------------------------------------------------------------

  static void _check(http.Response response, int expected, String fallback) {
    if (response.statusCode != expected) {
      throw FrameServiceException(
        _errorMessage(response, fallback),
        response.statusCode,
      );
    }
  }

  static String _errorMessage(http.Response response, String fallback) {
    try {
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic> && body['error'] is String) {
        return body['error'] as String;
      }
    } catch (_) {
      // Not JSON - use the fallback.
    }
    return fallback;
  }
}
