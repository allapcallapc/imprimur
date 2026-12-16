import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/models/frame.dart';
import 'package:imprimur/screens/frame_actions.dart';
import 'package:imprimur/screens/print_screen.dart';
import 'package:imprimur/services/backend_connection.dart';
import 'package:imprimur/services/frame_service.dart';
import 'package:imprimur/services/pdf_sharer.dart';

import '../support/fake_backend.dart';
import '../support/fake_photo_picker.dart';
import '../support/fake_secure_storage_platform.dart';
import '../support/localized_app.dart';

/// Keeps what it was asked to share instead of opening a share sheet.
class FakePdfSharer extends PdfSharer {
  Uint8List? pdf;
  String? filename;
  Object? error;

  @override
  Future<void> share(Uint8List pdf, String filename) async {
    if (error != null) throw error!;
    this.pdf = pdf;
    this.filename = filename;
  }
}

void main() {
  setUp(() {
    FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform();
  });

  // A 5 × 7 in frame with a 4 × 6 in opening (printed 4.24 × 6.24 in with
  // its extra edge) holding a 1200 × 1800 photo: 283 pixels per inch. An
  // 8 × 10 in frame with no opening holding a 400 × 500 photo: 50 pixels per
  // inch, and too large for Letter with its cut marks. A frame with no
  // photo, which isn't offered.
  List<Map<String, dynamic>> frames() => [
        {
          'id': 1,
          'name': 'Kitchen',
          'widthMm': 127.0,
          'heightMm': 177.8,
          'openingWidthMm': 101.6,
          'openingHeightMm': 152.4,
          'photoAssignedAt': 't1',
        },
        {'id': 2, 'name': 'Hall', 'widthMm': 203.2, 'heightMm': 254.0, 'photoAssignedAt': 't2'},
        {'id': 3, 'name': 'Empty', 'widthMm': 203.2, 'heightMm': 254.0},
      ];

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
  late FakePdfSharer sharer;

  Future<void> connect() async {
    final connection = BackendConnection();
    await connection.loadStored();
    await connection.connect(url: 'https://example.com', passphrase: 'letmein');
    service = FrameService(connection: connection, httpClient: backend.client);
  }

  Future<void> setUpBackend(WidgetTester tester, {List<Map<String, dynamic>>? frameList}) async {
    backend = FakeBackend(frames: frameList ?? frames());
    backend.photos[1] = await png(tester, 1200, 1800);
    backend.photos[2] = await png(tester, 400, 500);
    sharer = FakePdfSharer();
  }

  Future<void> pumpPrint(WidgetTester tester, {bool grey = false}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await connect();
    await tester.pumpWidget(localizedApp(
      home: PrintScreen(
        service: service,
        title: 'Gallery wall',
        sharer: sharer,
        frames: [
          for (final json in backend.frames) PrintableFrame(Frame.fromJson(json), blackAndWhite: grey),
        ],
      ),
    ));
    await tester.pump();
  }

  /// Lets the photos be downloaded and measured (real image decoding,
  /// outside the test's fake clock) until [done].
  Future<void> waitFor(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(done(), isTrue);
  }

  String text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;

  String button(WidgetTester tester) => tester
      .widget<Text>(find.descendant(of: find.byKey(const ValueKey('create-pdf')), matching: find.byType(Text)))
      .data!;

  testWidgets('offers each frame with a photo: its printed size, how sharp, and what fits the paper', (tester) async {
    await setUpBackend(tester);
    await pumpPrint(tester);
    await waitFor(tester, () => find.byKey(const ValueKey('print-ppi-2')).evaluate().isNotEmpty);

    expect(find.text('Kitchen'), findsOneWidget);
    expect(find.text('Hall'), findsOneWidget);
    expect(find.text('Empty'), findsNothing);
    // The kitchen frame has a mat: cut to the whole frame by default.
    expect(find.text('Printed 5 × 7 in'), findsOneWidget);
    expect(find.text('Printed 8 × 10 in'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('whole-frame'))).value, isTrue);
    expect(text(tester, 'print-ppi-1'), '283 pixels per inch: sharp.');
    expect(text(tester, 'print-ppi-2'), 'Only 50 pixels per inch: it may look blurry.');
    expect(find.byKey(const ValueKey('print-hint')), findsOneWidget);

    // Or to the photo alone, 3 mm past its opening on every side.
    await tester.tap(find.text('Cut to the whole frame'));
    await tester.pump();
    expect(find.text('Printed 4.24 × 6.24 in'), findsOneWidget);
    expect(find.text('Printed 5 × 7 in'), findsNothing);

    // The 8 × 10 gets a page of its own: two pages.
    expect(find.byKey(const ValueKey('print-oversized-1')), findsNothing);
    expect(text(tester, 'print-oversized-2'), 'Too large for Letter: printed on a page of its own.');
    expect(button(tester), 'Create PDF (2 pages)');

    // Each on its own page anyway: nothing is too large.
    await tester.tap(find.text('Page per photo'));
    await tester.pump();
    expect(find.byKey(const ValueKey('print-oversized-2')), findsNothing);
    expect(button(tester), 'Create PDF (2 pages)');

    // Only the kitchen's photo.
    await tester.tap(find.text('Hall'));
    await tester.pump();
    expect(button(tester), 'Create PDF (1 page)');

    // Nothing ticked: nothing to create.
    await tester.tap(find.text('Kitchen'));
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('create-pdf'))).onPressed, isNull);
  });

  testWidgets('ticks or unticks every photo at once', (tester) async {
    await setUpBackend(tester);
    await pumpPrint(tester);
    bool? allBox() => tester.widget<CheckboxListTile>(find.byKey(const ValueKey('select-all'))).value;
    bool ticked(int id) => tester.widget<CheckboxListTile>(find.byKey(ValueKey('print-frame-$id'))).value!;

    expect(find.text('All photos (2 of 2)'), findsOneWidget);
    expect(allBox(), isTrue);

    // All ticked: unticks them all.
    await tester.tap(find.byKey(const ValueKey('select-all')));
    await tester.pump();
    expect(find.text('All photos (0 of 2)'), findsOneWidget);
    expect(allBox(), isFalse);
    expect([ticked(1), ticked(2)], [false, false]);

    // Some ticked: shows a dash, and ticks them all.
    await tester.tap(find.text('Kitchen'));
    await tester.pump();
    expect(find.text('All photos (1 of 2)'), findsOneWidget);
    expect(allBox(), isNull);
    await tester.tap(find.byKey(const ValueKey('select-all')));
    await tester.pump();
    expect([ticked(1), ticked(2)], [true, true]);
    expect(button(tester), 'Create PDF (2 pages)');
  });

  testWidgets('creates the PDF of the ticked photos and shares it', (tester) async {
    await setUpBackend(tester);
    await pumpPrint(tester);
    await tester.tap(find.text('Hall'));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('create-pdf')));
    await tester.pump();
    expect(find.text('Creating the PDF…'), findsOneWidget);
    await waitFor(tester, () => sharer.pdf != null);
    await tester.pump();

    expect(sharer.filename, 'Gallery wall.pdf');
    final pdf = String.fromCharCodes(sharer.pdf!);
    expect(pdf, startsWith('%PDF'));
    expect(RegExp('/MediaBox').allMatches(pdf), hasLength(1));
    // Only the kitchen's photo is in it (1200 px wide; the hall's is 400).
    expect(pdf, contains('/Width 1200'));
    expect(pdf, isNot(contains('/Width 400')));
    expect(button(tester), 'Create PDF (1 page)');
  });

  testWidgets('says why when a photo can\'t be downloaded', (tester) async {
    await setUpBackend(tester);
    backend.failWith = 500;
    await pumpPrint(tester);
    await tester.tap(find.byKey(const ValueKey('create-pdf')));
    await waitFor(tester, () => find.byType(SnackBar).evaluate().isNotEmpty);

    expect(find.text('Boom (HTTP 500)'), findsOneWidget);
    expect(sharer.pdf, isNull);
  });

  testWidgets('says so when the PDF can\'t be created or shared', (tester) async {
    await setUpBackend(tester);
    sharer.error = Exception('no share sheet');
    await pumpPrint(tester);

    await tester.tap(find.byKey(const ValueKey('create-pdf')));
    await waitFor(tester, () => find.byType(SnackBar).evaluate().isNotEmpty);

    expect(find.text("Couldn't create the PDF."), findsOneWidget);
  });

  testWidgets('offers no whole-frame choice when no frame has a mat', (tester) async {
    await setUpBackend(tester, frameList: [frames()[1]]);
    await pumpPrint(tester);

    expect(find.byKey(const ValueKey('whole-frame')), findsNothing);
    expect(find.text('Printed 8 × 10 in'), findsOneWidget);
  });

  testWidgets('says there\'s nothing to print without photos', (tester) async {
    await setUpBackend(tester, frameList: [frames().last]);
    await pumpPrint(tester);

    expect(find.text('No photos to print yet. Choose a photo for a frame first.'), findsOneWidget);
    expect(find.byKey(const ValueKey('create-pdf')), findsNothing);
  });

  testWidgets('speaks French', (tester) async {
    await setUpBackend(tester);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await connect();
    await tester.pumpWidget(localizedApp(
      locale: const Locale('fr'),
      home: PrintScreen(
        service: service,
        title: 'Mur',
        sharer: sharer,
        frames: [for (final json in backend.frames) PrintableFrame(Frame.fromJson(json), blackAndWhite: false)],
      ),
    ));
    await waitFor(tester, () => find.byKey(const ValueKey('print-ppi-1')).evaluate().isNotEmpty);

    expect(find.text('Imprimée en 5 × 7 po'), findsOneWidget);
    expect(find.text('Couper au format du cadre'), findsOneWidget);
    expect(find.text('Toutes les photos (2 sur 2)'), findsOneWidget);
    expect(text(tester, 'print-ppi-1'), '283 pixels par pouce : nette.');
    expect(button(tester), 'Créer le PDF (2 pages)');
  });

  testWidgets('the frame menu prints that frame\'s photo, as it shows', (tester) async {
    await setUpBackend(tester);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await connect();
    final kitchen = Frame.fromJson({...backend.frames.first, 'blackAndWhite': true});
    await tester.pumpWidget(localizedApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showFrameActions(context, service, FakePhotoPicker(), const [], kitchen),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Print photo'));
    await tester.pumpAndSettle();

    final screen = tester.widget<PrintScreen>(find.byType(PrintScreen));
    expect(screen.title, 'Kitchen');
    expect([for (final f in screen.frames) (f.frame.id, f.blackAndWhite)], [(1, true)]);
  });
}
