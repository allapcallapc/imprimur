import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/models/frame.dart';
import 'package:imprimur/screens/crop_screen.dart';
import 'package:imprimur/screens/frame_actions.dart';
import 'package:imprimur/services/backend_connection.dart';
import 'package:imprimur/services/frame_service.dart';
import 'package:imprimur/widgets/frame_photo.dart';

import '../support/fake_backend.dart';
import '../support/fake_photo_picker.dart';
import '../support/fake_secure_storage_platform.dart';
import '../support/localized_app.dart';

void main() {
  setUp(() {
    FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform();
  });

  // A 7 × 5 in frame with a 5.5 × 3.5 in opening, holding a 1200 × 800
  // photo: 1200 px across 5.5 in is 218 pixels per inch.
  Map<String, dynamic> frameJson({Map<String, dynamic>? crop}) => {
        'id': 1,
        'name': 'House',
        'widthMm': 177.8,
        'heightMm': 127.0,
        'openingWidthMm': 139.7,
        'openingHeightMm': 88.9,
        'photoAssignedAt': 't1',
        'photoCrop': crop,
      };

  /// A real PNG of [width] × [height] pixels.
  Future<Uint8List> png(WidgetTester tester, int width, int height) async =>
      (await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawRect(
          Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
          Paint()..color = const Color(0xff336699),
        );
        final image = await recorder.endRecording().toImage(width, height);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return data!.buffer.asUint8List();
      }))!;

  late FakeBackend backend;
  late FrameService service;
  bool? saved;

  /// Pumps a page whose button opens the crop screen (or, with [menu], the
  /// frame's menu) for the backend's frame.
  Future<void> pumpOpener(WidgetTester tester, {bool menu = false}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final connection = BackendConnection();
    await connection.loadStored();
    await connection.connect(url: 'https://example.com', passphrase: 'letmein');
    service = FrameService(connection: connection, httpClient: backend.client);
    saved = null;
    await tester.pumpWidget(
      localizedApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final frame = Frame.fromJson(backend.frames.single);
                saved = menu
                    ? await showFrameActions(context, service, FakePhotoPicker(), const [], frame)
                    : await showCropScreen(context, service, frame);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    // Not pumpAndSettle: the crop screen spins while it reads the photo.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  /// Lets the photo's size be read (real image decoding, outside the
  /// test's fake clock).
  Future<void> waitForPhoto(WidgetTester tester) async {
    for (var i = 0; i < 50 && find.byKey(const ValueKey('print-resolution')).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('print-resolution')), findsOneWidget);
  }

  String resolution(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('print-resolution'))).data!;

  PhotoCrop shownCrop(WidgetTester tester) => tester.widget<FramePhoto>(find.byType(FramePhoto)).crop!;

  Future<void> setUpBackend(WidgetTester tester, {Map<String, dynamic>? crop}) async {
    backend = FakeBackend(frames: [frameJson(crop: crop)]);
    backend.photos[1] = await png(tester, 1200, 800);
  }

  testWidgets('says how sharp the print will be, warns when zoomed in too far, and saves the zoom', (tester) async {
    await setUpBackend(tester);
    await pumpOpener(tester);
    await waitForPhoto(tester);

    expect(find.text('Crop photo'), findsOneWidget);
    expect(resolution(tester), '218 pixels per inch printed at 5.5 × 3.5 in: sharp.');

    tester.widget<Slider>(find.byKey(const ValueKey('crop-zoom'))).onChanged!(math.log(2));
    await tester.pump();
    expect(shownCrop(tester).zoom, closeTo(2, 1e-9));
    expect(
      resolution(tester),
      'Only 109 pixels per inch printed at 5.5 × 3.5 in: it may look blurry. '
      'Zoom out, or choose a larger photo.',
    );

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final body = jsonDecode(backend.requestsTo('PATCH', '/frames/1').single.body) as Map<String, dynamic>;
    expect(body['photoAssignedAt'], 't1');
    final crop = PhotoCrop.fromJson(body['photoCrop'] as Map<String, dynamic>);
    expect(crop.zoom, closeTo(2, 1e-9));
    expect(crop.x, closeTo(0, 1e-9));
    expect(crop.y, closeTo(0, 1e-9));
    expect(saved, isTrue);
    expect(find.byType(CropScreen), findsNothing);
  });

  testWidgets('another save error keeps the screen open', (tester) async {
    await setUpBackend(tester);
    await pumpOpener(tester);
    await waitForPhoto(tester);
    backend.failWith = 500;

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Boom (HTTP 500)'), findsOneWidget);
    expect(find.byType(CropScreen), findsOneWidget);
  });

  testWidgets('reads the size of a photo', (tester) async {
    final bytes = await png(tester, 300, 200);
    final size = await tester.runAsync(() => photoPixelSize(bytes));
    expect(size, const Size(300, 200));
  });

  testWidgets('dragging moves the photo; Reset centres it again', (tester) async {
    await setUpBackend(tester, crop: {'zoom': 2.0, 'x': 0.0, 'y': 0.0});
    await pumpOpener(tester);
    await waitForPhoto(tester);
    expect(shownCrop(tester), const PhotoCrop(zoom: 2));

    // Dragging right brings the photo's left side into view.
    await tester.drag(find.byKey(const ValueKey('crop-area')), const Offset(150, 60));
    await tester.pump();
    final dragged = shownCrop(tester);
    expect(dragged.zoom, closeTo(2, 1e-9));
    expect(dragged.x, lessThan(0));
    expect(dragged.y, lessThan(0));

    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(shownCrop(tester), PhotoCrop.centred);

    // Saving the default clears the crop.
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(backend.frames.single['photoCrop'], isNull);
    expect(
      jsonDecode(backend.requestsTo('PATCH', '/frames/1').single.body),
      {'photoCrop': null, 'photoAssignedAt': 't1'},
    );
  });

  testWidgets('pinching zooms in', (tester) async {
    await setUpBackend(tester);
    await pumpOpener(tester);
    await waitForPhoto(tester);

    final centre = tester.getCenter(find.byKey(const ValueKey('crop-area')));
    final one = await tester.startGesture(centre - const Offset(20, 0));
    final two = await tester.startGesture(centre + const Offset(20, 0), pointer: 2);
    await tester.pump();
    for (var i = 1; i <= 10; i++) {
      await one.moveTo(centre - Offset(20.0 + 6 * i, 0));
      await two.moveTo(centre + Offset(20.0 + 6 * i, 0));
      await tester.pump();
    }
    await one.up();
    await two.up();
    await tester.pump();

    expect(shownCrop(tester).zoom, greaterThan(1.5));
  });

  testWidgets('a crop for a photo replaced meanwhile is refused, and the screen closes to reload', (tester) async {
    await setUpBackend(tester);
    await pumpOpener(tester);
    await waitForPhoto(tester);
    backend.frames.single['photoAssignedAt'] = 't2';

    tester.widget<Slider>(find.byKey(const ValueKey('crop-zoom'))).onChanged!(math.log(1.5));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text("The frame's photo changed meanwhile. Try again."), findsOneWidget);
    expect(find.byType(CropScreen), findsNothing);
    expect(saved, isTrue); // The caller reloads the frame.
    expect(backend.frames.single['photoCrop'], isNull);
  });

  testWidgets('the frame menu offers cropping only with a photo', (tester) async {
    await setUpBackend(tester);
    await pumpOpener(tester, menu: true);
    expect(find.text('Crop photo'), findsOneWidget);
    await tester.tap(find.text('Crop photo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(CropScreen), findsOneWidget);

    // A fresh app (else the crop screen is still open).
    await tester.pumpWidget(const SizedBox());
    backend = FakeBackend(frames: [{...frameJson(), 'photoAssignedAt': null}]);
    await pumpOpener(tester, menu: true);
    expect(find.text('Choose a photo'), findsOneWidget);
    expect(find.text('Crop photo'), findsNothing);
  });
}
