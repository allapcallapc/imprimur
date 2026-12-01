import 'dart:convert';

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
  FrameService({required BackendConnection connection, http.Client? httpClient})
      : _connection = connection,
        _httpClient = httpClient ?? http.Client();

  final BackendConnection _connection;
  final http.Client _httpClient;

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
