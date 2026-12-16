import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// An in-memory stand-in for the backend Worker's /sets, /frames,
/// /frames/:id/photo and /photo-history routes (see backend/src/index.ts),
/// for widget tests.
/// Records every request.
class FakeBackend {
  FakeBackend({
    List<Map<String, dynamic>> sets = const [],
    List<Map<String, dynamic>> frames = const [],
  })  : sets = [for (final s in sets) Map.of(s)],
        frames = [for (final f in frames) _withDefaults(f)];

  final List<Map<String, dynamic>> sets;
  final List<Map<String, dynamic>> frames;
  final List<http.Request> requests = [];

  /// Each frame's photo bytes, by frame id.
  final Map<int, Uint8List> photos = {};
  int _photoVersion = 0;

  /// Past photos, as the API sends them (oldest first), plus their bytes
  /// under 'bytes' (not sent). Replacing or removing a photo adds one.
  final List<Map<String, dynamic>> history = [];
  int _historyVersion = 0;

  /// Adds a past photo of frame [frameId] to [history], as if it was in it
  /// from [assignedAt] to [removedAt]. Returns its id.
  int addHistory(int frameId, Uint8List bytes, {required String assignedAt, required String removedAt, Map<String, dynamic>? photoCrop}) {
    final id = 1000 + history.length;
    history.add({
      'id': id,
      'frameId': frameId,
      'assignedAt': assignedAt,
      'removedAt': removedAt,
      'photoCrop': photoCrop,
      'bytes': bytes,
    });
    return id;
  }

  /// Moves frame [frame]'s photo, if any, into [history].
  void _archive(Map<String, dynamic> frame) {
    final id = frame['id'] as int;
    final bytes = photos[id];
    if (bytes == null) return;
    addHistory(
      id,
      bytes,
      assignedAt: frame['photoAssignedAt'] as String,
      removedAt: '2026-12-03T10:00:00.${(++_historyVersion).toString().padLeft(3, '0')}Z',
      photoCrop: frame['photoCrop'] as Map<String, dynamic>?,
    );
  }

  static Map<String, dynamic> _historyJson(Map<String, dynamic> entry) =>
      {for (final e in entry.entries) if (e.key != 'bytes') e.key: e.value};

  /// When set, every request answers this status with an error body -
  /// with [failCode] as its code, if set (see backend/src/index.ts).
  int? failWith;
  String? failCode;

  /// When set, every answer waits for it (e.g. a Completer's future), to
  /// see what the app does while a request is under way.
  Future<void>? hold;

  late final http.Client client = MockClient(_handle);

  static Map<String, dynamic> _withDefaults(Map<String, dynamic> frame) => {
        'widthMm': 203.2,
        'heightMm': 254.0,
        'unit': 'in',
        'setId': null,
        'xMm': null,
        'yMm': null,
        'photoAssignedAt': null,
        'photoCrop': null,
        ...frame,
      };

  int _nextId() {
    var max = 0;
    for (final row in [...sets, ...frames]) {
      final id = row['id'] as int;
      if (id > max) max = id;
    }
    return max + 1;
  }

  List<http.Request> requestsTo(String method, String path) => [
        for (final r in requests)
          if (r.method == method && r.url.path == path) r,
      ];

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request);
    if (hold != null) await hold;
    if (failWith != null) {
      return _json({'error': 'Boom', 'code': ?failCode}, failWith!);
    }
    final segments = request.url.pathSegments;
    if (segments.first == 'photo-history') return _handleHistory(request, segments);
    if (segments.length == 3 && segments[2] == 'photo') {
      return _handlePhoto(request, int.parse(segments[1]));
    }
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    final id = segments.length > 1 ? int.parse(segments[1]) : null;

    switch ((request.method, segments.first)) {
      case ('GET', 'sets'):
        return _json(sets, 200);
      case ('POST', 'sets'):
        final set = {'id': _nextId(), 'name': body['name'], 'blackAndWhite': body['blackAndWhite'] ?? false};
        sets.add(set);
        return _json(set, 201);
      case ('PATCH', 'sets'):
        final set = sets.firstWhere((s) => s['id'] == id);
        set.addAll(body);
        return _json(set, 200);
      case ('DELETE', 'sets'):
        sets.removeWhere((s) => s['id'] == id);
        for (final f in frames.where((f) => f['setId'] == id)) {
          f
            ..['setId'] = null
            ..['xMm'] = null
            ..['yMm'] = null;
        }
        return http.Response('', 204);
      case ('GET', 'frames'):
        return _json(frames, 200);
      case ('POST', 'frames'):
        final frame = _withDefaults({'id': _nextId(), ...body});
        if (frame['setId'] != null) {
          frame['xMm'] ??= 0.0;
          frame['yMm'] ??= 0.0;
        }
        frames.add(frame);
        return _json(frame, 201);
      case ('PATCH', 'frames'):
        final frame = frames.firstWhere((f) => f['id'] == id);
        if (body.containsKey('photoCrop')) {
          // A crop is for one photo, like the backend's.
          if (body.remove('photoAssignedAt') != frame['photoAssignedAt']) {
            return _json({'error': 'Photo changed.', 'code': 'photo_changed'}, 409);
          }
        }
        frame.addAll(body);
        if (frame['setId'] == null) {
          frame
            ..['xMm'] = null
            ..['yMm'] = null;
        } else {
          frame['xMm'] ??= 0.0;
          frame['yMm'] ??= 0.0;
        }
        return _json(frame, 200);
      case ('DELETE', 'frames'):
        frames.removeWhere((f) => f['id'] == id);
        photos.remove(id);
        history.removeWhere((h) => h['frameId'] == id);
        return http.Response('', 204);
    }
    return _json({'error': 'Not found'}, 404);
  }

  http.Response _handlePhoto(http.Request request, int id) {
    final frame = frames.where((f) => f['id'] == id).firstOrNull;
    if (frame == null) return _json({'error': 'Frame not found.'}, 404);
    switch (request.method) {
      case 'PUT':
        _archive(frame);
        photos[id] = request.bodyBytes;
        frame['photoAssignedAt'] = '2026-12-02T10:00:00.${(++_photoVersion).toString().padLeft(3, '0')}Z';
        frame['photoCrop'] = null;
        return _json(frame, 200);
      case 'GET':
        final bytes = photos[id];
        if (bytes == null) return _json({'error': 'This frame has no photo.'}, 404);
        return http.Response.bytes(bytes, 200);
      case 'DELETE':
        _archive(frame);
        photos.remove(id);
        frame['photoAssignedAt'] = null;
        frame['photoCrop'] = null;
        return _json(frame, 200);
    }
    return _json({'error': 'Not found'}, 404);
  }

  http.Response _handleHistory(http.Request request, List<String> segments) {
    if (segments.length == 1 && request.method == 'GET') {
      final frameId = int.tryParse(request.url.queryParameters['frameId'] ?? '');
      final setId = int.tryParse(request.url.queryParameters['setId'] ?? '');
      final frameIds = {
        for (final f in frames)
          if (f['id'] == frameId || (setId != null && f['setId'] == setId)) f['id'] as int,
      };
      return _json(
        [
          for (final h in history.reversed)
            if (frameIds.contains(h['frameId'])) _historyJson(h),
        ],
        200,
      );
    }
    final id = int.parse(segments[1]);
    final entry = history.where((h) => h['id'] == id).firstOrNull;
    if (entry == null) {
      return _json({'error': 'This photo is no longer in the history.', 'code': 'history_not_found'}, 404);
    }
    switch ((request.method, segments.length > 2 ? segments[2] : null)) {
      case ('GET', 'photo'):
        return http.Response.bytes(entry['bytes'] as Uint8List, 200);
      case ('POST', 'restore'):
        final frameId = entry['frameId'] as int;
        final frame = frames.firstWhere((f) => f['id'] == frameId);
        _archive(frame);
        photos[frameId] = entry['bytes'] as Uint8List;
        frame['photoAssignedAt'] = '2026-12-02T10:00:00.${(++_photoVersion).toString().padLeft(3, '0')}Z';
        frame['photoCrop'] = entry['photoCrop'];
        return _json(frame, 200);
      case ('DELETE', null):
        history.remove(entry);
        return http.Response('', 204);
    }
    return _json({'error': 'Not found'}, 404);
  }

  static http.Response _json(Object body, int status) =>
      http.Response(jsonEncode(body), status);
}
