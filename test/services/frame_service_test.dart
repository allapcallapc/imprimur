import 'dart:convert';

import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/models/frame.dart';
import 'package:imprimur/services/backend_connection.dart';
import 'package:imprimur/services/frame_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fake_secure_storage_platform.dart';

Map<String, dynamic> frameJson(int id, {int? setId, double? xMm, double? yMm}) => {
      'id': id,
      'name': 'Frame $id',
      'widthMm': 203.2,
      'heightMm': 254,
      'unit': 'in',
      'setId': setId,
      'xMm': xMm,
      'yMm': yMm,
    };

void main() {
  late BackendConnection connection;

  setUp(() async {
    FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform();
    connection = BackendConnection();
    await connection.loadStored();
    await connection.connect(url: 'https://example.com', passphrase: 'letmein');
  });

  /// A service whose single expected request is checked by [expectRequest].
  FrameService serviceAnswering(
    int status,
    Object? body,
    void Function(http.Request request) expectRequest,
  ) {
    final client = MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer letmein');
      expectRequest(request);
      return http.Response(body == null ? '' : jsonEncode(body), status);
    });
    return FrameService(connection: connection, httpClient: client);
  }

  group('frames', () {
    test('listFrames GETs /frames', () async {
      final service = serviceAnswering(200, [frameJson(1)], (request) {
        expect(request.method, 'GET');
        expect(request.url.toString(), 'https://example.com/frames');
      });

      final frames = await service.listFrames();

      expect(frames.single.name, 'Frame 1');
      expect(frames.single.sizeLabel, '8 × 10 in');
    });

    test('addFrame POSTs the draft', () async {
      final service = serviceAnswering(201, frameJson(7, setId: 2, xMm: 0, yMm: 0), (request) {
        expect(request.method, 'POST');
        expect(request.url.path, '/frames');
        expect(jsonDecode(request.body), {
          'name': 'Bedroom',
          'widthMm': 203.2,
          'heightMm': 254.0,
          'unit': 'in',
          'setId': 2,
        });
      });

      final frame = await service.addFrame(const FrameDraft(
        name: 'Bedroom',
        widthMm: 203.2,
        heightMm: 254,
        unit: LengthUnit.inch,
        setId: 2,
      ));

      expect(frame.id, 7);
      expect(frame.setId, 2);
    });

    test('updateFrame PATCHes the draft', () async {
      final service = serviceAnswering(200, frameJson(3), (request) {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/frames/3');
        expect((jsonDecode(request.body) as Map)['unit'], 'cm');
      });

      await service.updateFrame(
        3,
        const FrameDraft(name: 'X', widthMm: 100, heightMm: 100, unit: LengthUnit.cm),
      );
    });

    test('moveFrame PATCHes only the position', () async {
      final service = serviceAnswering(200, frameJson(3, setId: 1, xMm: 12.5, yMm: 40), (request) {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/frames/3');
        expect(jsonDecode(request.body), {'xMm': 12.5, 'yMm': 40.0});
      });

      final frame = await service.moveFrame(3, 12.5, 40);

      expect(frame.xMm, 12.5);
    });

    test('assignFrame PATCHes only the set', () async {
      final service = serviceAnswering(200, frameJson(3), (request) {
        expect(jsonDecode(request.body), {'setId': null});
      });

      await service.assignFrame(3, null);
    });

    test('deleteFrame DELETEs /frames/:id', () async {
      final service = serviceAnswering(204, null, (request) {
        expect(request.method, 'DELETE');
        expect(request.url.path, '/frames/9');
      });

      await service.deleteFrame(9);
    });
  });

  group('sets', () {
    test('listSets GETs /sets', () async {
      final service = serviceAnswering(200, [
        {'id': 1, 'name': 'Living room'},
      ], (request) {
        expect(request.method, 'GET');
        expect(request.url.path, '/sets');
      });

      expect((await service.listSets()).single.name, 'Living room');
    });

    test('addSet POSTs the name', () async {
      final service = serviceAnswering(201, {'id': 4, 'name': 'Hall'}, (request) {
        expect(request.method, 'POST');
        expect(jsonDecode(request.body), {'name': 'Hall'});
      });

      expect((await service.addSet('Hall')).id, 4);
    });

    test('renameSet PATCHes /sets/:id', () async {
      final service = serviceAnswering(200, {'id': 4, 'name': 'Hallway'}, (request) {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/sets/4');
        expect(jsonDecode(request.body), {'name': 'Hallway'});
      });

      expect((await service.renameSet(4, 'Hallway')).name, 'Hallway');
    });

    test('deleteSet DELETEs /sets/:id', () async {
      final service = serviceAnswering(204, null, (request) {
        expect(request.method, 'DELETE');
        expect(request.url.path, '/sets/4');
      });

      await service.deleteSet(4);
    });
  });

  group('errors', () {
    test('throw with the server message', () async {
      final service = serviceAnswering(401, {'error': 'Unauthorized'}, (_) {});

      expect(
        service.listFrames(),
        throwsA(isA<FrameServiceException>()
            .having((e) => e.message, 'message', 'Unauthorized')
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.toString(), 'toString', 'Unauthorized (HTTP 401)')),
      );
    });

    test('fall back to a generic message when the body is not JSON', () async {
      final client = MockClient((request) async => http.Response('oops', 500));
      final service = FrameService(connection: connection, httpClient: client);

      for (final call in <Future<Object?> Function()>[
        service.listSets,
        () => service.addSet('x'),
        () => service.renameSet(1, 'x'),
        () => service.deleteSet(1),
        () => service.moveFrame(1, 0, 0),
        () => service.deleteFrame(1),
      ]) {
        await expectLater(call(), throwsA(isA<FrameServiceException>()));
      }
    });
  });
}
