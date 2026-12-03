import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/main.dart';
import 'package:imprimur/screens/connect_screen.dart';
import 'package:imprimur/screens/home_screen.dart';
import 'package:imprimur/screens/set_screen.dart';
import 'package:imprimur/screens/settings_screen.dart';
import 'package:imprimur/services/backend_connection.dart';
import 'package:imprimur/widgets/wall_canvas.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../support/fake_backend.dart';
import '../support/fake_photo_picker.dart';
import '../support/fake_secure_storage_platform.dart';

void main() {
  setUp(() {
    FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform();
    // Settings (opened from home) shows the app version.
    PackageInfo.setMockInitialValues(
      appName: 'Imprimur',
      packageName: 'com.imprimur.app',
      version: '0.3.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  Future<void> pumpHome(
    WidgetTester tester,
    FakeBackend backend, {
    FakePhotoPicker? picker,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final connection = BackendConnection();
    await connection.loadStored();
    await connection.connect(url: 'https://example.com', passphrase: 'letmein');
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: connection,
        child: MaterialApp(
          home: HomeScreen(
            httpClientOverride: backend.client,
            checkForUpdates: false,
            photoPicker: picker ?? FakePhotoPicker(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('lists sets with a preview and the frames without a set', (tester) async {
    await pumpHome(
      tester,
      FakeBackend(
        sets: [
          {'id': 1, 'name': 'Living room wall'},
        ],
        frames: [
          {'id': 2, 'name': 'Big one', 'setId': 1, 'xMm': 0.0, 'yMm': 0.0},
          {'id': 3, 'name': 'Small one', 'setId': 1, 'xMm': 300.0, 'yMm': 0.0},
          {'id': 4, 'name': 'Loose', 'widthMm': 300.0, 'heightMm': 400.0, 'unit': 'cm'},
        ],
      ),
    );

    expect(find.text('Living room wall'), findsOneWidget);
    expect(find.text('2 frames'), findsOneWidget);
    expect(find.byType(WallCanvas), findsOneWidget);
    expect(find.text('Frames without a set'), findsOneWidget);
    expect(find.text('Loose'), findsOneWidget);
    expect(find.text('30 × 40 cm'), findsOneWidget);
  });

  testWidgets('shows an empty state when there is nothing yet', (tester) async {
    await pumpHome(tester, FakeBackend());

    expect(find.textContaining('No sets yet'), findsOneWidget);
  });

  testWidgets('shows the error and a retry button when loading fails', (tester) async {
    final backend = FakeBackend()..failWith = 500;
    await pumpHome(tester, backend);

    expect(find.textContaining('Boom'), findsOneWidget);

    backend.failWith = null;
    await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
    await tester.pumpAndSettle();

    expect(find.textContaining('No sets yet'), findsOneWidget);
  });

  testWidgets('creates a set and opens it', (tester) async {
    final backend = FakeBackend();
    await pumpHome(tester, backend);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New set'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Gallery wall');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(backend.sets.single['name'], 'Gallery wall');
    expect(find.byType(SetScreen), findsOneWidget);
    expect(find.textContaining('No frames in this set yet'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Gallery wall'), findsOneWidget);
    expect(find.text('0 frames'), findsOneWidget);
  });

  testWidgets('creates a frame without a set, in centimetres', (tester) async {
    final backend = FakeBackend();
    await pumpHome(tester, backend);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New frame'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('frame-name')), 'Hallway');
    await tester.tap(find.text('Centimeters'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('frame-width')), '30');
    await tester.enterText(find.byKey(const ValueKey('frame-height')), '40,5');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    final sent = jsonDecode(backend.requestsTo('POST', '/frames').single.body);
    expect(sent, {
      'name': 'Hallway',
      'widthMm': 300.0,
      'heightMm': 405.0,
      'unit': 'cm',
      'setId': null,
    });
    expect(find.text('30 × 40.5 cm'), findsOneWidget);
  });

  testWidgets('edits a frame without a set', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    await pumpHome(tester, backend);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit frame'));
    await tester.pumpAndSettle();
    expect(find.text('Edit frame'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('frame-name')), 'Renamed');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(backend.requestsTo('PATCH', '/frames/1'), hasLength(1));
    expect(find.text('Renamed'), findsOneWidget);
  });

  testWidgets('deletes a frame after confirming', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    await pumpHome(tester, backend);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit frame'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete "Loose"?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(backend.frames, isEmpty);
    expect(find.text('Loose'), findsNothing);
  });

  testWidgets('shows a snackbar when saving fails', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    await pumpHome(tester, backend);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit frame'));
    await tester.pumpAndSettle();
    backend.failWith = 400;
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('Boom (HTTP 400)'), findsOneWidget);
  });

  testWidgets('assigns a photo to a frame from the gallery', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    await pumpHome(tester, backend, picker: FakePhotoPicker(onePixelPng));
    expect(find.byKey(const ValueKey('photo-1')), findsNothing);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    expect(find.text('Remove photo'), findsNothing);
    await tester.tap(find.text('Choose a photo'));
    await tester.pumpAndSettle();

    expect(backend.requestsTo('PUT', '/frames/1/photo'), hasLength(1));
    expect(backend.photos[1], onePixelPng);
    // Shown as the frame's thumbnail, without downloading it back.
    expect(find.byKey(const ValueKey('photo-1')), findsOneWidget);
    expect(backend.requestsTo('GET', '/frames/1/photo'), isEmpty);
  });

  testWidgets('backing out of the gallery changes nothing', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    final picker = FakePhotoPicker();
    await pumpHome(tester, backend, picker: picker);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose a photo'));
    await tester.pumpAndSettle();

    expect(picker.opened, 1);
    expect(backend.requestsTo('PUT', '/frames/1/photo'), isEmpty);
  });

  testWidgets('replaces and removes a frame\'s photo', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose', 'photoAssignedAt': '2026-12-01T10:00:00.000Z'},
    ]);
    backend.photos[1] = onePixelPng;
    final picker = FakePhotoPicker(Uint8List.fromList([...onePixelPng]));
    await pumpHome(tester, backend, picker: picker);
    expect(find.byKey(const ValueKey('photo-1')), findsOneWidget);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replace photo'));
    await tester.pumpAndSettle();
    expect(backend.requestsTo('PUT', '/frames/1/photo'), hasLength(1));

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(backend.requestsTo('DELETE', '/frames/1/photo'), hasLength(1));
    expect(backend.photos, isEmpty);
    expect(find.byKey(const ValueKey('photo-1')), findsNothing);
  });

  testWidgets('shows a snackbar when the upload fails', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    await pumpHome(tester, backend, picker: FakePhotoPicker(onePixelPng));

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    backend.failWith = 400;
    await tester.tap(find.text('Choose a photo'));
    await tester.pumpAndSettle();

    expect(find.text('Boom (HTTP 400)'), findsOneWidget);
    expect(find.text('Uploading the photo…'), findsNothing);
  });

  testWidgets('the menu previews the photo in the frame\'s shape, even a tall one', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Tall', 'widthMm': 200.0, 'heightMm': 600.0, 'photoAssignedAt': '2026-12-01T10:00:00.000Z'},
    ]);
    backend.photos[1] = onePixelPng;
    await pumpHome(tester, backend);

    await tester.tap(find.text('Tall'));
    await tester.pumpAndSettle();

    final preview = tester.getSize(find.byKey(const ValueKey('photo-1')).last);
    expect(preview.width / preview.height, closeTo(200 / 600, 0.01));
  });

  testWidgets('says so when the gallery can\'t be opened', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    final picker = FakePhotoPicker()..error = Exception('photo access denied');
    await pumpHome(tester, backend, picker: picker);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose a photo'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not open your photos'), findsOneWidget);
    expect(backend.requestsTo('PUT', '/frames/1/photo'), isEmpty);
  });

  testWidgets('the settings button opens settings', (tester) async {
    await pumpHome(tester, FakeBackend());

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('https://example.com'), findsOneWidget);
    expect(find.text('Version 0.3.0'), findsOneWidget);
  });

  testWidgets('disconnecting from settings leads back to the connect screen', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    // A saved connection, as after an earlier launch.
    final earlier = BackendConnection();
    await earlier.loadStored();
    await earlier.connect(url: 'https://example.com', passphrase: 'letmein');

    // The whole app, so this goes through its real screen switching.
    await tester.pumpWidget(const ImprimurApp());
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Disconnect'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Disconnect'));
    await tester.pumpAndSettle();

    expect(find.byType(ConnectScreen), findsOneWidget);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.byType(HomeScreen), findsNothing);
  },
      // Not Android: the app checks GitHub for updates at launch there, and
      // a test shouldn't make that real request.
      variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
