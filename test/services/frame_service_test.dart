import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/models/frame.dart';
import 'package:imprimur/services/backend_connection.dart';
import 'package:imprimur/services/frame_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fake_backend.dart';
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
      expect(frames.single.widthMm, closeTo(203.2, 1e-9));
      expect(frames.single.unit, LengthUnit.inch);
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
          'openingWidthMm': null,
          'openingHeightMm': null,
          'blackAndWhite': null,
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

    test('cropPhoto PATCHes the crop with the photo it is for, or null to reset it', () async {
      const frame = Frame(id: 3, name: 'F', widthMm: 200, heightMm: 250, photoAssignedAt: '2026-12-02T10:00:00.000Z');
      final service = serviceAnswering(
        200,
        {...frameJson(3), 'photoAssignedAt': frame.photoAssignedAt, 'photoCrop': {'zoom': 2, 'x': 0.5, 'y': -1}},
        (request) {
          expect(request.method, 'PATCH');
          expect(request.url.path, '/frames/3');
          expect(jsonDecode(request.body), {
            'photoCrop': {'zoom': 2.0, 'x': 0.5, 'y': -1.0},
            'photoAssignedAt': '2026-12-02T10:00:00.000Z',
          });
        },
      );
      final cropped = await service.cropPhoto(frame, const PhotoCrop(zoom: 2, x: 0.5, y: -1));
      expect(cropped.photoCrop, const PhotoCrop(zoom: 2, x: 0.5, y: -1));

      final resetting = serviceAnswering(200, frameJson(3), (request) {
        expect(jsonDecode(request.body), {'photoCrop': null, 'photoAssignedAt': '2026-12-02T10:00:00.000Z'});
      });
      await resetting.cropPhoto(frame, null);
    });

    test('setBlackAndWhite PATCHes the set\'s default', () async {
      final service = serviceAnswering(200, {'id': 4, 'name': 'Wall', 'blackAndWhite': true}, (request) {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/sets/4');
        expect(jsonDecode(request.body), {'blackAndWhite': true});
      });
      expect((await service.setBlackAndWhite(4, true)).blackAndWhite, isTrue);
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

  group('photos', () {
    final bytes = Uint8List.fromList([0xff, 0xd8, 0xff, 1, 2, 3]);
    Map<String, dynamic> withPhoto(String assignedAt) =>
        {...frameJson(1), 'photoAssignedAt': assignedAt};

    test('setPhoto PUTs the raw image bytes and returns the frame', () async {
      final service = serviceAnswering(200, withPhoto('t1'), (request) {
        expect(request.method, 'PUT');
        expect(request.url.toString(), 'https://example.com/frames/1/photo');
        expect(request.headers['Content-Type'], startsWith('application/octet-stream'));
        expect(request.bodyBytes, bytes);
      });

      final frame = await service.setPhoto(1, bytes);

      expect(frame.photoAssignedAt, 't1');
      // What was just uploaded isn't downloaded again.
      expect((await service.photo(frame)).bytes, bytes);
    });

    test('setPhoto refuses a photo over the backend\'s limit without sending it', () async {
      final service = serviceAnswering(200, null, (_) => fail('sent'));

      expect(
        service.setPhoto(1, Uint8List(FrameService.maxPhotoBytes + 1)),
        throwsA(isA<FrameServiceException>()
            .having((e) => e.statusCode, 'statusCode', 413)
            .having((e) => e.message, 'message', 'The photo must be at most 25 MB.')
            .having((e) => e.code, 'code', 'photo_too_large')),
      );
    });

    test('photo downloads once per assigned photo, and again once replaced', () async {
      var downloads = 0;
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/frames/1/photo');
        downloads++;
        return http.Response.bytes([downloads], 200);
      });
      final service = FrameService(connection: connection, httpClient: client);
      final first = Frame.fromJson(withPhoto('t1'));

      expect((await service.photo(first)).bytes, [1]);
      expect((await service.photo(first)).bytes, [1]);
      expect(downloads, 1);

      expect((await service.photo(Frame.fromJson(withPhoto('t2')))).bytes, [2]);
      expect(downloads, 2);
    });

    test('a newer photo than asked for is cached as the version it is', () async {
      var downloads = 0;
      final client = MockClient((request) async {
        downloads++;
        // The frame list said t1, but the photo was replaced since: t2.
        return http.Response.bytes([9], 200, headers: {'x-photo-assigned-at': 't2'});
      });
      final service = FrameService(connection: connection, httpClient: client);

      final photo = await service.photo(Frame.fromJson(withPhoto('t1')));
      expect(photo.bytes, [9]);
      expect(photo.assignedAt, 't2');
      // After a refresh the frame says t2: already downloaded.
      expect((await service.photo(Frame.fromJson(withPhoto('t2')))).bytes, [9]);
      expect(downloads, 1);
    });

    test('a stale frame gets the newer cached photo instead of downloading again', () async {
      var downloads = 0;
      final client = MockClient((request) async {
        downloads++;
        return http.Response.bytes([9], 200, headers: {'x-photo-assigned-at': 't2'});
      });
      final service = FrameService(connection: connection, httpClient: client);

      await service.photo(Frame.fromJson(withPhoto('t2')));
      final stale = await service.photo(Frame.fromJson(withPhoto('t1')));
      expect(stale.assignedAt, 't2');
      expect(downloads, 1);
    });

    test('a failed download is retried next time', () async {
      var attempts = 0;
      final client = MockClient((request) async =>
          ++attempts == 1 ? http.Response('{"error":"Boom"}', 500) : http.Response.bytes([7], 200));
      final service = FrameService(connection: connection, httpClient: client);
      final frame = Frame.fromJson(withPhoto('t1'));

      await expectLater(service.photo(frame), throwsA(isA<FrameServiceException>()));
      expect((await service.photo(frame)).bytes, [7]);
    });

    /// A service whose photo downloads are 6 bytes each, counted per frame.
    ({FrameService service, Map<int, int> downloads}) countingService({int cacheBytes = 12}) {
      final downloads = <int, int>{};
      final client = MockClient((request) async {
        if (request.method == 'DELETE') return http.Response('', 204);
        final id = int.parse(request.url.pathSegments[1]);
        downloads[id] = (downloads[id] ?? 0) + 1;
        return http.Response.bytes(List.filled(6, id), 200);
      });
      return (
        service: FrameService(connection: connection, httpClient: client, photoCacheBytes: cacheBytes),
        downloads: downloads,
      );
    }

    Frame photoFrame(int id) => Frame.fromJson({...frameJson(id), 'photoAssignedAt': 't1'});

    test('photo keeps only about photoCacheBytes, dropping the least recently used', () async {
      final (:service, :downloads) = countingService();
      await service.photo(photoFrame(1));
      await service.photo(photoFrame(2));
      await service.photo(photoFrame(1)); // 1 is now the most recently used.
      await service.photo(photoFrame(3)); // 18 bytes > 12: drops 2.

      await service.photo(photoFrame(1));
      expect(downloads[1], 1);
      await service.photo(photoFrame(2));
      expect(downloads[2], 2);
    });

    test('deleteFrame drops the frame\'s photo', () async {
      final (:service, :downloads) = countingService();
      await service.photo(photoFrame(1));
      await service.deleteFrame(1);
      await service.photo(photoFrame(1));
      expect(downloads[1], 2);
    });

    test('removePhoto DELETEs it and returns the frame', () async {
      final service = serviceAnswering(200, frameJson(1), (request) {
        expect(request.method, 'DELETE');
        expect(request.url.toString(), 'https://example.com/frames/1/photo');
      });

      expect((await service.removePhoto(1)).hasPhoto, isFalse);
    });
  });

  group('photo history', () {
    final first = Uint8List.fromList([1, 1, 1]);
    final second = Uint8List.fromList([2, 2, 2]);

    test('photoHistory GETs a frame\'s or a set\'s past photos', () async {
      final service = serviceAnswering(
        200,
        [
          {
            'id': 7,
            'frameId': 1,
            'assignedAt': '2026-12-01T10:00:00.000Z',
            'removedAt': '2026-12-05T10:00:00.000Z',
            'photoCrop': {'zoom': 2, 'x': 0.5, 'y': -1},
          },
        ],
        (request) {
          expect(request.method, 'GET');
          expect(request.url.toString(), 'https://example.com/photo-history?setId=3');
        },
      );

      final entry = (await service.photoHistory(setId: 3)).single;
      expect(entry.id, 7);
      expect(entry.frameId, 1);
      expect(entry.removedAt, '2026-12-05T10:00:00.000Z');
      expect(entry.photoCrop, const PhotoCrop(zoom: 2, x: 0.5, y: -1));
    });

    test('a replaced photo is in the history, downloaded once, labelled as it was then', () async {
      final backend = FakeBackend(frames: [frameJson(1)]);
      final service = FrameService(connection: connection, httpClient: backend.client);
      final was = await service.setPhoto(1, first);
      await service.setPhoto(1, second);

      final entry = (await service.photoHistory(frameId: 1)).single;
      expect(entry.assignedAt, was.photoAssignedAt);
      final photo = await service.historyPhoto(entry);
      expect(photo.bytes, first);
      expect(photo.assignedAt, was.photoAssignedAt);
      await service.historyPhoto(entry);
      expect(backend.requestsTo('GET', '/photo-history/${entry.id}/photo'), hasLength(1));
    });

    test('putBackPhoto restores it without downloading it again as the frame\'s photo', () async {
      final backend = FakeBackend(frames: [frameJson(1)]);
      final service = FrameService(connection: connection, httpClient: backend.client);
      await service.cropPhoto(await service.setPhoto(1, first), const PhotoCrop(zoom: 2, x: 0, y: 0));
      await service.setPhoto(1, second);
      final entry = (await service.photoHistory(frameId: 1)).single;
      await service.historyPhoto(entry);

      final frame = await service.putBackPhoto(entry);

      expect(frame.photoCrop, const PhotoCrop(zoom: 2, x: 0, y: 0));
      expect((await service.photo(frame)).bytes, first);
      expect(backend.requestsTo('GET', '/frames/1/photo'), isEmpty);
      // The photo it replaced is now in the history too.
      expect(await service.photoHistory(frameId: 1), hasLength(2));
    });

    test('deleteHistoryPhoto DELETEs it; a deleted one is history_not_found', () async {
      final backend = FakeBackend(frames: [frameJson(1)]);
      final service = FrameService(connection: connection, httpClient: backend.client);
      await service.setPhoto(1, first);
      await service.removePhoto(1);
      final entry = (await service.photoHistory(frameId: 1)).single;

      await service.deleteHistoryPhoto(entry);

      expect(await service.photoHistory(frameId: 1), isEmpty);
      expect(
        service.putBackPhoto(entry),
        throwsA(isA<FrameServiceException>()
            .having((e) => e.code, 'code', 'history_not_found')
            .having((e) => e.request, 'request', FrameRequest.putBackPhoto)),
      );
    });
  });

  group('errors', () {
    test('throw with the server message, its code and what failed', () async {
      final service = serviceAnswering(401, {'error': 'Unauthorized', 'code': 'unauthorized'}, (_) {});

      expect(
        service.listFrames(),
        throwsA(isA<FrameServiceException>()
            .having((e) => e.message, 'message', 'Unauthorized')
            .having((e) => e.code, 'code', 'unauthorized')
            .having((e) => e.request, 'request', FrameRequest.loadFrames)
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.toString(), 'toString', 'Unauthorized (HTTP 401)')),
      );
    });

    test('fall back to a generic message when the body is not JSON', () async {
      final client = MockClient((request) async => http.Response('oops', 500));
      final service = FrameService(connection: connection, httpClient: client);

      final calls = <FrameRequest, Future<Object?> Function()>{
        FrameRequest.loadSets: service.listSets,
        FrameRequest.addSet: () => service.addSet('x'),
        FrameRequest.renameSet: () => service.renameSet(1, 'x'),
        FrameRequest.saveSet: () => service.setBlackAndWhite(1, true),
        FrameRequest.deleteSet: () => service.deleteSet(1),
        FrameRequest.saveFrame: () => service.moveFrame(1, 0, 0),
        FrameRequest.saveCrop: () => service.cropPhoto(
              const Frame(id: 1, name: 'F', widthMm: 1, heightMm: 1, photoAssignedAt: 'a'),
              PhotoCrop.centred,
            ),
        FrameRequest.deleteFrame: () => service.deleteFrame(1),
        FrameRequest.savePhoto: () => service.setPhoto(1, Uint8List(1)),
        FrameRequest.removePhoto: () => service.removePhoto(1),
      };
      for (final MapEntry(key: request, value: call) in calls.entries) {
        await expectLater(
          call(),
          throwsA(isA<FrameServiceException>()
              .having((e) => e.request, 'request', request)
              .having((e) => e.message, 'message', request.failureMessage)
              .having((e) => e.code, 'code', isNull)),
        );
      }
    });
  });
}
