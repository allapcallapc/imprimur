import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/services/update_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  setUpAll(() {
    // checkForUpdate() is a no-op off Android (see UpdateService.isSupported)
    // - the test host platform otherwise defaults to whatever's running the
    // test runner, not Android.
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDownAll(() {
    debugDefaultTargetPlatformOverride = null;
  });

  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'Imprimur',
      packageName: 'com.imprimur.app',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  Map<String, dynamic> releaseJson({
    String tag = 'v1.1.0',
    List<Map<String, dynamic>>? assets,
  }) => {
    'tag_name': tag,
    'assets': assets ??
        [
          {
            'name': 'app-release.apk',
            'browser_download_url': 'https://github.com/allapcallapc/imprimur/releases/download/$tag/app-release.apk',
          },
        ],
  };

  UpdateService serviceFor(http.Client client) => UpdateService(httpClient: client);

  test('returns UpdateInfo when a newer release exists', () async {
    final client = MockClient((request) async {
      expect(request.url.toString(), 'https://api.github.com/repos/allapcallapc/imprimur/releases/latest');
      return http.Response(jsonEncode(releaseJson()), 200);
    });

    final update = await serviceFor(client).checkForUpdate();

    expect(update, isNotNull);
    expect(update!.version, '1.1.0');
    expect(update.downloadUrl, contains('app-release.apk'));
  });

  test('returns null when already on the latest version', () async {
    final client = MockClient((request) async => http.Response(jsonEncode(releaseJson(tag: 'v1.0.0')), 200));

    final update = await serviceFor(client).checkForUpdate();

    expect(update, isNull);
  });

  test('returns null when the latest release is older (no downgrade prompts)', () async {
    final client = MockClient((request) async => http.Response(jsonEncode(releaseJson(tag: 'v0.9.0')), 200));

    final update = await serviceFor(client).checkForUpdate();

    expect(update, isNull);
  });

  test('returns null when the release has no APK asset', () async {
    final client = MockClient((request) async => http.Response(jsonEncode(releaseJson(assets: [])), 200));

    final update = await serviceFor(client).checkForUpdate();

    expect(update, isNull);
  });

  test('returns null on a non-200 response', () async {
    final client = MockClient((request) async => http.Response('not found', 404));

    final update = await serviceFor(client).checkForUpdate();

    expect(update, isNull);
  });

  test('returns null on a network error', () async {
    final client = MockClient((request) async => throw Exception('network down'));

    final update = await serviceFor(client).checkForUpdate();

    expect(update, isNull);
  });

  test('strips a leading "v" from the tag name', () async {
    final client = MockClient((request) async => http.Response(jsonEncode(releaseJson(tag: 'v2.0.0')), 200));

    final update = await serviceFor(client).checkForUpdate();

    expect(update!.version, '2.0.0');
  });

  group('downloadApk', () {
    late Directory dir;
    const update = UpdateInfo(version: '1.1.0', downloadUrl: 'https://example.com/app-release.apk');

    setUp(() async => dir = await Directory.systemTemp.createTemp('imprimur_update_test'));
    tearDown(() => dir.delete(recursive: true));

    File apk() => File('${dir.path}/apk_updates/imprimur-update.apk');

    /// Answers the APK request with [chunks], then [after]: the end of the
    /// download, or nothing more (a stalled connection) when it never
    /// completes.
    UpdateService serviceSending(
      List<List<int>> chunks, {
      int status = 200,
      Future<void>? after,
      Duration stallTimeout = const Duration(seconds: 30),
    }) {
      final client = MockClient.streaming((request, _) async {
        final body = StreamController<List<int>>();
        for (final chunk in chunks) {
          body.add(chunk);
        }
        (after ?? Future<void>.value()).then((_) => body.close());
        return http.StreamedResponse(body.stream, status, contentLength: 4);
      });
      return UpdateService(
        httpClient: client,
        downloadDirectory: () async => dir,
        stallTimeout: stallTimeout,
      );
    }

    test('writes the APK and reports progress', () async {
      final progress = <double>[];
      final file = await serviceSending([
        [1, 2],
        [3, 4],
      ]).downloadApk(update, onProgress: progress.add);

      expect(await file.readAsBytes(), [1, 2, 3, 4]);
      expect(progress, [0.5, 1.0]);
    });

    test('gives up when the download stalls, and deletes the partial file', () async {
      final service = serviceSending(
        [
          [1, 2],
        ],
        after: Completer<void>().future, // Never sends the rest.
        stallTimeout: const Duration(milliseconds: 50),
      );

      await expectLater(service.downloadApk(update), throwsA(isA<TimeoutException>()));
      expect(apk().existsSync(), isFalse);
    });

    test('gives up when the download never starts', () async {
      final service = UpdateService(
        httpClient: MockClient.streaming((request, _) => Completer<http.StreamedResponse>().future),
        downloadDirectory: () async => dir,
        stallTimeout: const Duration(milliseconds: 50),
      );

      await expectLater(service.downloadApk(update), throwsA(isA<TimeoutException>()));
    });

    test('refuses an error page instead of saving it as the APK, without waiting for it', () async {
      // An earlier download's APK.
      apk().createSync(recursive: true);
      // The error page never finishes: refused all the same.
      final service = serviceSending([utf8.encode('Not Found')], status: 404, after: Completer<void>().future);

      await expectLater(service.downloadApk(update), throwsA(isA<http.ClientException>()));
      expect(apk().existsSync(), isFalse);
    });

    test('closes an answer that comes after giving up', () async {
      final answer = Completer<http.StreamedResponse>();
      var cancelled = false;
      final body = StreamController<List<int>>(onCancel: () => cancelled = true);
      final service = UpdateService(
        httpClient: MockClient.streaming((request, _) => answer.future),
        downloadDirectory: () async => dir,
        stallTimeout: const Duration(milliseconds: 50),
      );

      await expectLater(service.downloadApk(update), throwsA(isA<TimeoutException>()));
      answer.complete(http.StreamedResponse(body.stream, 200));
      await pumpEventQueue();

      expect(cancelled, isTrue);
    });
  });
}
