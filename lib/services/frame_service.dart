import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/frame.dart';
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

  Future<List<Frame>> listFrames() async {
    final response = await _httpClient.get(
      _uri('/frames'),
      headers: _connection.authHeaders,
    );
    if (response.statusCode != 200) {
      throw FrameServiceException(
        _errorMessage(response, 'Could not load frames.'),
        response.statusCode,
      );
    }
    final list = jsonDecode(response.body) as List<dynamic>;
    return list
        .map((e) => Frame.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Frame> addFrame(String name) async {
    final response = await _httpClient.post(
      _uri('/frames'),
      headers: _connection.authHeaders,
      body: jsonEncode({'name': name}),
    );
    if (response.statusCode != 201) {
      throw FrameServiceException(
        _errorMessage(response, 'Could not add the frame.'),
        response.statusCode,
      );
    }
    return Frame.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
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
