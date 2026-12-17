import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/models/frame_set.dart';
import 'package:imprimur/screens/crop_screen.dart';
import 'package:imprimur/screens/print_screen.dart';
import 'package:imprimur/screens/set_screen.dart';
import 'package:imprimur/services/backend_connection.dart';
import 'package:imprimur/services/frame_service.dart';
import 'package:imprimur/services/hint_store.dart';
import 'package:imprimur/widgets/frame_photo.dart';

import '../support/fake_backend.dart';
import '../support/fake_photo_picker.dart';
import '../support/fake_secure_storage_platform.dart';
import '../support/localized_app.dart';
import '../support/photo_finders.dart';

void main() {
  setUp(() {
    FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform();
  });

  const set = FrameSet(id: 1, name: 'Living room wall');

  /// Pumps a home page with a button that opens the set screen, so popping
  /// the set screen has somewhere to go back to.
  Future<void> pumpSet(WidgetTester tester, FakeBackend backend, {Locale locale = const Locale('en')}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final connection = BackendConnection();
    await connection.loadStored();
    await connection.connect(url: 'https://example.com', passphrase: 'letmein');
    final service = FrameService(connection: connection, httpClient: backend.client);
    FrameSet current(FrameSet set) =>
        backend.sets.where((s) => s['id'] == set.id).map(FrameSet.fromJson).firstOrNull ?? set;
    await tester.pumpWidget(
      localizedApp(
        locale: locale,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SetScreen(
                    service: service,
                    // As the backend has them, like the home screen passes them.
                    set: current(set),
                    sets: [current(set), current(const FrameSet(id: 9, name: 'Other wall'))],
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  FakeBackend backendWithFrames() => FakeBackend(
        sets: [
          {'id': 1, 'name': 'Living room wall'},
          {'id': 9, 'name': 'Other wall'},
        ],
        frames: [
          {'id': 2, 'name': 'Couple', 'setId': 1, 'xMm': 0.0, 'yMm': 0.0},
          {'id': 3, 'name': 'Dog', 'setId': 1, 'xMm': 400.0, 'yMm': 0.0, 'unit': 'cm', 'widthMm': 200.0, 'heightMm': 250.0},
          {'id': 4, 'name': 'Elsewhere', 'setId': 9, 'xMm': 0.0, 'yMm': 0.0},
          {'id': 5, 'name': 'Loose'},
        ],
      );

  testWidgets('draws the set\'s frames to scale', (tester) async {
    await pumpSet(tester, backendWithFrames());

    expect(find.text('Living room wall'), findsOneWidget);
    expect(find.text('Couple'), findsOneWidget);
    expect(find.text('Dog'), findsOneWidget);
    expect(find.text('Elsewhere'), findsNothing);
    expect(find.text('Loose'), findsNothing);

    final couple = tester.getSize(find.byKey(const ValueKey('frame-2')));
    final dog = tester.getSize(find.byKey(const ValueKey('frame-3')));
    expect(couple.width / dog.width, closeTo(203.2 / 200, 0.01));
    expect(couple.height / couple.width, closeTo(254 / 203.2, 0.01));
  });

  testWidgets('dragging a frame saves its position, kept inside the wall', (tester) async {
    final backend = backendWithFrames();
    await pumpSet(tester, backend);

    final wall = tester.getSize(find.byKey(const ValueKey('wall')));
    // The wall is 750 mm wide here: the dog frame's right edge (400 + 200)
    // plus WallLayout's 150 mm margin. Convert the drag from mm to pixels.
    final mmPerPixel = 750 / wall.width;
    final drag = Offset(0, 600 / mmPerPixel);
    await tester.drag(find.text('Dog'), drag);
    await tester.pumpAndSettle();

    final patch = backend.requestsTo('PATCH', '/frames/3').single;
    final body = jsonDecode(patch.body) as Map<String, dynamic>;
    expect(body.keys, {'xMm', 'yMm'});
    expect(body['xMm'], closeTo(400, 0.001));
    // Dragged 600 mm down, but held inside the drawn wall (600 mm tall,
    // WallLayout's minimum), so it stops where its bottom edge meets the
    // wall's: 600 - 250 = 350 mm.
    expect(body['yMm'], closeTo(350, 0.001));
  });

  testWidgets('the hint shows until a frame is dragged, then never again', (tester) async {
    const hint = 'Drag to place a frame, tap it for its photo.';
    await pumpSet(tester, backendWithFrames());
    expect(find.text(hint), findsOneWidget);

    await tester.drag(find.text('Dog'), const Offset(0, 40));
    await tester.pumpAndSettle();
    expect(find.text(hint), findsNothing);

    // Kept on the device: a set opened again doesn't show it.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Dog'), findsOneWidget);
    expect(find.text(hint), findsNothing);
  });

  testWidgets('in French: the chips, the hint and the name\'s dialog', (tester) async {
    await pumpSet(tester, backendWithFrames(), locale: const Locale('fr'));

    expect(find.widgetWithText(ActionChip, 'Imprimer'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Historique'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'N&B'), findsOneWidget);
    expect(find.text('Glissez un cadre pour le placer, touchez-le pour sa photo.'), findsOneWidget);
    await tester.tap(find.byTooltip('Renommer ou supprimer la composition'));
    await tester.pumpAndSettle();
    expect(find.text('Supprimer la composition'), findsOneWidget);
  });

  testWidgets('a drag before the saved hint flag is read hides the hint for good', (tester) async {
    final hints = _SlowHints();
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final connection = BackendConnection();
    await connection.loadStored();
    await connection.connect(url: 'https://example.com', passphrase: 'letmein');
    final backend = backendWithFrames();
    await tester.pumpWidget(localizedApp(
      home: SetScreen(
        service: FrameService(connection: connection, httpClient: backend.client),
        set: set,
        sets: const [set],
        hints: hints,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.drag(find.text('Dog'), const Offset(0, 40));
    await tester.pumpAndSettle();
    hints.read.complete(false);
    await tester.pumpAndSettle();

    expect(find.text('Drag to place a frame, tap it for its photo.'), findsNothing);
    expect(hints.saved, isTrue);
  });

  testWidgets('History is off for a set without frames', (tester) async {
    await pumpSet(tester, FakeBackend(sets: [{'id': 1, 'name': 'Living room wall'}]));
    expect(tester.widget<ActionChip>(find.widgetWithText(ActionChip, 'History')).onPressed, isNull);
    expect(tester.widget<ActionChip>(find.widgetWithText(ActionChip, 'Print')).onPressed, isNotNull);
  });

  testWidgets('puts a frame back when saving its move fails', (tester) async {
    final backend = backendWithFrames();
    await pumpSet(tester, backend);
    final before = tester.getTopLeft(find.byKey(const ValueKey('frame-3')));

    backend.failWith = 500;
    await tester.drag(find.text('Dog'), const Offset(0, 150));
    await tester.pumpAndSettle();

    expect(find.text('Boom (HTTP 500)'), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const ValueKey('frame-3'))), before);
  });

  testWidgets('adds a frame without a set to the set', (tester) async {
    final backend = backendWithFrames();
    await pumpSet(tester, backend);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();

    expect(jsonDecode(backend.requestsTo('PATCH', '/frames/5').single.body), {'setId': 1});
    expect(find.text('Loose'), findsOneWidget);
  });

  testWidgets('adds a new frame to the set', (tester) async {
    final backend = FakeBackend(sets: [
      {'id': 1, 'name': 'Living room wall'},
    ]);
    await pumpSet(tester, backend);
    expect(find.textContaining('No frames in this set yet'), findsOneWidget);

    // No frames without a set: + goes straight to the new frame dialog.
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('frame-name')), 'Wedding');
    await tester.enterText(find.byKey(const ValueKey('frame-width')), '11');
    await tester.enterText(find.byKey(const ValueKey('frame-height')), '14');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    final sent = jsonDecode(backend.requestsTo('POST', '/frames').single.body);
    expect(sent['setId'], 1);
    expect(sent['unit'], 'in');
    expect(sent['widthMm'], closeTo(279.4, 0.001));
    expect(find.text('Wedding'), findsOneWidget);
  });

  testWidgets('tapping a frame edits it; moving it to another set removes it here', (tester) async {
    final backend = backendWithFrames();
    await pumpSet(tester, backend);

    await tester.tap(find.text('Couple'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit frame'));
    await tester.pumpAndSettle();
    expect(find.text('Edit frame'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('frame-set')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other wall').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final sent = jsonDecode(backend.requestsTo('PATCH', '/frames/2').single.body);
    expect(sent['setId'], 9);
    expect(find.text('Couple'), findsNothing);
  });

  testWidgets('draws each frame\'s photo inside it', (tester) async {
    final backend = backendWithFrames();
    backend.frames.first['photoAssignedAt'] = '2026-12-01T10:00:00.000Z';
    backend.photos[2] = onePixelPng;
    await pumpSet(tester, backend);

    expect(find.byKey(const ValueKey('photo-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('photo-3')), findsNothing);
    // The photo takes the label's place.
    expect(find.text('Couple'), findsNothing);
    expect(find.text('Dog'), findsOneWidget);
  });

  testWidgets('draws a photo only in its frame\'s opening, centred in the mat', (tester) async {
    final backend = backendWithFrames();
    backend.frames.first
      ..['widthMm'] = 279.4
      ..['heightMm'] = 355.6
      ..['openingWidthMm'] = 190.5
      ..['openingHeightMm'] = 241.3
      ..['photoAssignedAt'] = '2026-12-01T10:00:00.000Z';
    backend.photos[2] = onePixelPng;
    await pumpSet(tester, backend);

    final frame = tester.getRect(find.byKey(const ValueKey('frame-2')));
    final opening = tester.getRect(find.byKey(const ValueKey('opening-2')));
    // To scale, and centred.
    expect(opening.width / frame.width, closeTo(190.5 / 279.4, 0.01));
    expect(opening.height / frame.height, closeTo(241.3 / 355.6, 0.01));
    expect(opening.center.dx, closeTo(frame.center.dx, 0.5));
    expect(opening.center.dy, closeTo(frame.center.dy, 0.5));
    // The photo fills the opening, not the frame.
    expect(tester.getRect(find.byKey(const ValueKey('photo-2'))), opening);
  });

  testWidgets('an opening as large as the frame keeps its shape inside the moulding', (tester) async {
    final backend = backendWithFrames();
    backend.frames.first
      ..['widthMm'] = 100.0
      ..['heightMm'] = 300.0
      ..['openingWidthMm'] = 100.0
      ..['openingHeightMm'] = 300.0;
    await pumpSet(tester, backend);

    final opening = tester.getSize(find.byKey(const ValueKey('opening-2')));
    expect(opening.width / opening.height, closeTo(1 / 3, 0.01));
  });

  testWidgets('shows a frame\'s opening, empty, before it has a photo, labelled with its outer size', (tester) async {
    final backend = backendWithFrames();
    backend.frames.first
      ..['openingWidthMm'] = 127.0
      ..['openingHeightMm'] = 177.8;
    await pumpSet(tester, backend);

    expect(find.byKey(const ValueKey('opening-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('opening-3')), findsNothing);
    expect(find.text('Couple'), findsOneWidget);
    // The outer size alone, so the label isn't shrunk to fit the opening.
    expect(find.text('8 × 10 in'), findsOneWidget);
    expect(find.textContaining('opening'), findsNothing);
  });

  testWidgets('tapping the set\'s name renames it', (tester) async {
    final backend = backendWithFrames();
    await pumpSet(tester, backend);

    await tester.tap(find.byTooltip('Rename or delete the set'));
    await tester.pumpAndSettle();
    expect(find.text('Rename set'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Gallery');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('Gallery'), findsOneWidget);
    expect(backend.sets.first['name'], 'Gallery');
  });

  group('black and white', () {
    /// The wall's set with photos in the couple (id 2) and dog (id 3)
    /// frames; the dog frame chose colour for itself.
    FakeBackend photoWall({bool setDefault = false}) {
      final backend = backendWithFrames();
      backend.sets.first['blackAndWhite'] = setDefault;
      for (final frame in backend.frames.take(2)) {
        frame['photoAssignedAt'] = '2026-12-01T10:00:00.000Z';
        backend.photos[frame['id'] as int] = onePixelPng;
      }
      backend.frames[1]['blackAndWhite'] = false;
      return backend;
    }

    final coupleGrey = greyPhoto(2);
    final dogGrey = greyPhoto(3);

    Future<void> toggle(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilterChip, 'B&W'));
      await tester.pumpAndSettle();
    }

    bool chipOn(WidgetTester tester) =>
        tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'B&W')).selected;

    testWidgets('the set\'s default turns its photos grey, except a frame that chose colour', (tester) async {
      final backend = photoWall();
      await pumpSet(tester, backend);
      expect(coupleGrey, findsNothing);
      expect(dogGrey, findsNothing);

      await toggle(tester);

      expect(jsonDecode(backend.requestsTo('PATCH', '/sets/1').single.body), {'blackAndWhite': true});
      expect(backend.sets.first['blackAndWhite'], isTrue);
      expect(coupleGrey, findsOneWidget);
      expect(dogGrey, findsNothing);

      // The chip shows it on; tapping it again goes back to colour.
      expect(chipOn(tester), isTrue);
      await toggle(tester);
      expect(chipOn(tester), isFalse);
      expect(backend.sets.first['blackAndWhite'], isFalse);
      expect(coupleGrey, findsNothing);
    });

    testWidgets('a frame\'s menu and crop screen show its photo grey too', (tester) async {
      await pumpSet(tester, photoWall(setDefault: true));
      expect(coupleGrey, findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('frame-2')));
      await tester.pumpAndSettle();
      // On the wall and in the menu's preview.
      expect(coupleGrey, findsNWidgets(2));

      await tester.tap(find.text('Crop photo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // The crop screen reads the photo's size first (real decoding).
      for (var i = 0; i < 50 && find.byKey(const ValueKey('print-resolution')).evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.pump(); // Its photo, already downloaded.
      expect(find.descendant(of: find.byType(CropScreen), matching: coupleGrey), findsOneWidget);
    });

    testWidgets('shows the change at once, and ignores the chip until it is saved', (tester) async {
      final backend = photoWall();
      await pumpSet(tester, backend);
      expect(chipOn(tester), isFalse);
      final reply = Completer<void>();
      backend.hold = reply.future;

      await toggle(tester);
      expect(coupleGrey, findsOneWidget);
      expect(chipOn(tester), isTrue);

      // Off until it's saved.
      expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'B&W')).onSelected, isNull);
      await toggle(tester);
      expect(chipOn(tester), isTrue);

      reply.complete();
      await tester.pumpAndSettle();
      expect(backend.requestsTo('PATCH', '/sets/1'), hasLength(1));
      expect(backend.sets.first['blackAndWhite'], isTrue);
      expect(coupleGrey, findsOneWidget);
      expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'B&W')).onSelected, isNotNull);
    });

    testWidgets('a failed change says so and leaves the photos as they were', (tester) async {
      final backend = photoWall();
      await pumpSet(tester, backend);
      backend.failWith = 500;

      await toggle(tester);

      expect(find.text('Boom (HTTP 500)'), findsOneWidget);
      expect(coupleGrey, findsNothing);
    });

    testWidgets('the Print chip prints the set\'s photos, grey as they show on the wall', (tester) async {
      await pumpSet(tester, photoWall(setDefault: true));
      expect(chipOn(tester), isTrue);

      await tester.tap(find.widgetWithText(ActionChip, 'Print'));
      await tester.pumpAndSettle();

      final screen = tester.widget<PrintScreen>(find.byType(PrintScreen));
      expect(screen.title, 'Living room wall');
      // Every frame of the set (those without a photo aren't offered).
      expect({for (final f in screen.frames) f.frame.name: f.blackAndWhite}, {'Couple': true, 'Dog': false});
      expect(find.byKey(const ValueKey('print-frame-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('print-frame-3')), findsOneWidget);
    });
  });

  group('history', () {
    Future<void> openHistory(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(ActionChip, 'History'));
      await tester.pumpAndSettle();
    }

    /// Couple got a photo on Nov 20, replaced on Dec 10; Dog got one on
    /// Dec 1 (local times, so the days don't depend on the time zone).
    FakeBackend backendWithChanges() {
      String iso(DateTime t) => t.toUtc().toIso8601String();
      final backend = backendWithFrames();
      backend.frames[0]['photoAssignedAt'] = iso(DateTime(2026, 12, 10, 12));
      backend.photos[2] = onePixelPng;
      backend.addHistory(
        2,
        Uint8List.fromList([...onePixelPng]),
        assignedAt: iso(DateTime(2026, 6, 20, 12)),
        removedAt: iso(DateTime(2026, 12, 10, 12)),
      );
      backend.frames[1]['photoAssignedAt'] = iso(DateTime(2026, 12, 1, 12));
      backend.photos[3] = onePixelPng;
      return backend;
    }

    testWidgets('steps through each photo change, read-only, until back to today', (tester) async {
      final backend = backendWithChanges();
      await pumpSet(tester, backend);

      await openHistory(tester);

      expect(backend.requestsTo('GET', '/photo-history').single.url.query, 'setId=1');
      // Grouped by half year, the latest change shown first.
      expect(find.text('Jan–Jun 2026'), findsOneWidget);
      expect(find.text('Jul–Dec 2026'), findsOneWidget);
      expect(find.text('Dec 10, 2026 · Couple: photo replaced'), findsOneWidget);
      expect(find.byKey(const ValueKey('highlighted-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('highlighted-3')), findsNothing);
      // Read-only.
      expect(find.byType(FloatingActionButton), findsNothing);
      await tester.tap(find.byKey(const ValueKey('photo-3')));
      await tester.pumpAndSettle();
      expect(find.text('Edit frame'), findsNothing);

      await tester.tap(find.byTooltip('Previous page'));
      await tester.pumpAndSettle();
      expect(find.text('Dec 1, 2026 · Dog: new photo'), findsOneWidget);
      expect(find.byKey(const ValueKey('highlighted-3')), findsOneWidget);
      // Couple still had its first photo then.
      expect(backend.requestsTo('GET', '/photo-history/1000/photo'), hasLength(1));

      // Its highlight going away doesn't rebuild (reload) Dog's photo.
      final dogPhoto = find.ancestor(of: find.byKey(const ValueKey('photo-3')), matching: find.byType(FramePhoto));
      final before = tester.state(dogPhoto);
      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('highlighted-3')), findsNothing);
      expect(tester.state(dogPhoto), same(before));
      await tester.tap(find.byTooltip('Previous page'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Jun 20'));
      await tester.pumpAndSettle();
      expect(find.text('Jun 20, 2026 · Couple: new photo'), findsOneWidget);
      expect(find.byKey(const ValueKey('photo-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('photo-3')), findsNothing);
      expect(find.text('Dog'), findsOneWidget);

      // No renaming or deleting from the history.
      await tester.tap(find.byKey(const ValueKey('set-name')));
      await tester.pumpAndSettle();
      expect(find.text('Rename set'), findsNothing);

      await tester.tap(find.text('Back to today'));
      await tester.pumpAndSettle();
      expect(find.textContaining(' · '), findsNothing);
      expect(find.byType(FloatingActionButton), findsOneWidget);
    });

    testWidgets('a second tap while it loads loads it once', (tester) async {
      final backend = backendWithChanges();
      await pumpSet(tester, backend);
      final reply = Completer<void>();
      backend.hold = reply.future;

      await tester.tap(find.widgetWithText(ActionChip, 'History'));
      await tester.pump();
      await tester.tap(find.widgetWithText(ActionChip, 'History'));
      await tester.pump();
      reply.complete();
      backend.hold = null;
      await tester.pumpAndSettle();

      expect(backend.requestsTo('GET', '/photo-history'), hasLength(1));
      expect(find.text('Dec 10, 2026 · Couple: photo replaced'), findsOneWidget);
    });

    testWidgets('says so when no photo has changed yet', (tester) async {
      await pumpSet(tester, backendWithFrames());

      await openHistory(tester);

      expect(find.text('No photo changes in this set yet.'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsOneWidget);
    });
  });

  testWidgets('deletes the set from its name\'s dialog after confirming, and goes back', (tester) async {
    final backend = backendWithFrames();
    await pumpSet(tester, backend);

    await tester.tap(find.byTooltip('Rename or delete the set'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete set'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Its frames are kept'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(backend.sets.map((s) => s['id']), [9]);
    expect(find.byType(SetScreen), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('shows the error and retries', (tester) async {
    final backend = backendWithFrames()..failWith = 500;
    await pumpSet(tester, backend);
    expect(find.text('Boom (HTTP 500)'), findsOneWidget);

    backend.failWith = null;
    await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Couple'), findsOneWidget);
  });
}

/// A HintStore whose saved flag is read only when [read] completes.
class _SlowHints extends HintStore {
  final read = Completer<bool>();
  bool saved = false;

  @override
  Future<bool> setHintDone() => read.future;

  @override
  Future<void> doneWithSetHint() async => saved = true;
}
