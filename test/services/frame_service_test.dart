import 'dart:convert';

import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/services/backend_connection.dart';
import 'package:imprimur/services/frame_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fake_secure_storage_platform.dart';

void main() {
  late BackendConnection connection;

  setUp(() async {
    FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform();
    connection = BackendConnection();
    await connection.loadStored();
    await connection.connect(url: 'https://example.com', passphrase: 'letmein');
  });

  test('listFrames GETs /frames with the passphrase', () async {
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.toString(), 'https://example.com/frames');
      expect(request.headers['Authorization'], 'Bearer letmein');
      return http.Response(jsonEncode([{'id': 1, 'name': 'Staircase'}]), 200);
    });

    final frames =
        await FrameService(connection: connection, httpClient: client).listFrames();

    expect(frames.single.name, 'Staircase');
  });

  test('listFrames throws with the server message on error', () async {
    final client = MockClient(
      (request) async => http.Response(jsonEncode({'error': 'Unauthorized'}), 401),
    );

    expect(
      FrameService(connection: connection, httpClient: client).listFrames(),
      throwsA(isA<FrameServiceException>()
          .having((e) => e.message, 'message', 'Unauthorized')
          .having((e) => e.statusCode, 'statusCode', 401)),
    );
  });

  test('addFrame POSTs the name and returns the created frame', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(jsonDecode(request.body), {'name': 'Bedroom'});
      return http.Response(jsonEncode({'id': 7, 'name': 'Bedroom'}), 201);
    });

    final frame =
        await FrameService(connection: connection, httpClient: client).addFrame('Bedroom');

    expect(frame.id, 7);
  });

  test('addFrame falls back to a generic message for non-JSON errors', () async {
    final client = MockClient((request) async => http.Response('boom', 500));

    expect(
      FrameService(connection: connection, httpClient: client).addFrame('X'),
      throwsA(isA<FrameServiceException>()
          .having((e) => e.message, 'message', 'Could not add the frame.')),
    );
  });
}
