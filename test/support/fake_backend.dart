import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// An in-memory stand-in for the backend Worker's /sets and /frames routes
/// (see backend/src/index.ts), for widget tests. Records every request.
class FakeBackend {
  FakeBackend({
    List<Map<String, dynamic>> sets = const [],
    List<Map<String, dynamic>> frames = const [],
  })  : sets = [for (final s in sets) Map.of(s)],
        frames = [for (final f in frames) _withDefaults(f)];

  final List<Map<String, dynamic>> sets;
  final List<Map<String, dynamic>> frames;
  final List<http.Request> requests = [];

  /// When set, every request answers this status with an error body.
  int? failWith;

  late final http.Client client = MockClient(_handle);

  static Map<String, dynamic> _withDefaults(Map<String, dynamic> frame) => {
        'widthMm': 203.2,
        'heightMm': 254.0,
        'unit': 'in',
        'setId': null,
        'xMm': null,
        'yMm': null,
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
    if (failWith != null) {
      return _json({'error': 'Boom'}, failWith!);
    }
    final segments = request.url.pathSegments;
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    final id = segments.length > 1 ? int.parse(segments[1]) : null;

    switch ((request.method, segments.first)) {
      case ('GET', 'sets'):
        return _json(sets, 200);
      case ('POST', 'sets'):
        final set = {'id': _nextId(), 'name': body['name']};
        sets.add(set);
        return _json(set, 201);
      case ('PATCH', 'sets'):
        final set = sets.firstWhere((s) => s['id'] == id);
        set['name'] = body['name'];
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
        return http.Response('', 204);
    }
    return _json({'error': 'Not found'}, 404);
  }

  static http.Response _json(Object body, int status) =>
      http.Response(jsonEncode(body), status);
}
