import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/models/frame.dart';
import 'package:imprimur/widgets/frame_photo.dart';

import '../support/fake_photo_picker.dart';

Frame frame({String assignedAt = 't1'}) => Frame(
      id: 1,
      name: 'A',
      widthMm: 100,
      heightMm: 100,
      photoAssignedAt: assignedAt,
    );

void main() {
  /// Pumps [photo] in a fixed-size box (again: a rebuild).
  Future<void> pump(WidgetTester tester, FramePhoto photo) => tester.pumpWidget(
        MaterialApp(
          home: Center(child: SizedBox(width: 100, height: 100, child: photo)),
        ),
      );

  testWidgets('loads the photo once, however often it rebuilds', (tester) async {
    var loads = 0;
    Future<PhotoData> load(Frame f) async {
      loads++;
      return (bytes: onePixelPng, assignedAt: f.photoAssignedAt!);
    }

    final shown = frame();
    for (var i = 0; i < 5; i++) {
      await pump(tester, FramePhoto(frame: shown, load: load));
    }
    await tester.pump();

    expect(loads, 1);
    expect(find.byKey(const ValueKey('photo-1')), findsOneWidget);
  });

  testWidgets('loads again once the frame gets another photo', (tester) async {
    var loads = 0;
    Future<PhotoData> load(Frame f) async {
      loads++;
      return (bytes: onePixelPng, assignedAt: f.photoAssignedAt!);
    }

    await pump(tester, FramePhoto(frame: frame(), load: load));
    await pump(tester, FramePhoto(frame: frame(assignedAt: 't2'), load: load));

    expect(loads, 2);
  });

  testWidgets('a failed photo is not retried on rebuilds, only when the frame is reloaded', (tester) async {
    var loads = 0;
    Future<PhotoData> load(Frame _) async {
      loads++;
      throw Exception('404');
    }

    final shown = frame();
    await pump(tester, FramePhoto(frame: shown, load: load));
    await tester.pump();
    expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);

    // Rebuilds (e.g. every drag movement on the wall) don't retry.
    for (var i = 0; i < 5; i++) {
      await pump(tester, FramePhoto(frame: shown, load: load));
    }
    expect(loads, 1);

    // A reload gives a new Frame for the same photo: that retries.
    await pump(tester, FramePhoto(frame: frame(), load: load));
    await tester.pump();
    expect(loads, 2);
  });

  testWidgets('while a new photo loads, the old one stays labelled as the old version', (tester) async {
    final next = Completer<PhotoData>();
    Future<PhotoData> load(Frame f) => f.photoAssignedAt == 't1'
        ? Future.value((bytes: onePixelPng, assignedAt: 't1'))
        : next.future;
    Image shown() => tester.widget<Image>(find.byKey(const ValueKey('photo-1')));

    await pump(tester, FramePhoto(frame: frame(), load: load));
    await tester.pump();
    final before = shown().image;

    // The frame now has photo t2, still downloading: the old picture stays
    // up, still labelled t1, so it can't be cached as t2.
    await pump(tester, FramePhoto(frame: frame(assignedAt: 't2'), load: load));
    expect(shown().image, before);

    final newBytes = Uint8List.fromList([...onePixelPng]);
    next.complete((bytes: newBytes, assignedAt: 't2'));
    await tester.pump();
    await tester.pump();
    expect(shown().image, isNot(before));
  });

  testWidgets('rebuilding with the same photo keeps the same image', (tester) async {
    final photo = (bytes: onePixelPng, assignedAt: 't1');
    final shown = frame();
    await pump(tester, FramePhoto(frame: shown, load: (_) async => photo));
    await tester.pump();
    final first = tester.widget<Image>(find.byKey(const ValueKey('photo-1'))).image;
    await pump(tester, FramePhoto(frame: shown, load: (_) async => photo));
    expect(tester.widget<Image>(find.byKey(const ValueKey('photo-1'))).image, first);
  });

  group('crop', () {
    Future<void> pumpCropped(WidgetTester tester, Frame shown, {PhotoCrop? crop}) async {
      await pump(
        tester,
        FramePhoto(
          frame: shown,
          load: (f) async => (bytes: onePixelPng, assignedAt: f.photoAssignedAt!),
          crop: crop,
        ),
      );
      await tester.pump();
    }

    Image image(WidgetTester tester) => tester.widget<Image>(find.byKey(const ValueKey('photo-1')));
    final zoom = find.byKey(const ValueKey('photo-zoom-1'));

    testWidgets('an uncropped photo covers the box, centred, not zoomed', (tester) async {
      await pumpCropped(tester, frame());
      expect(image(tester).fit, BoxFit.cover);
      expect(image(tester).alignment, Alignment.center);
      expect(zoom, findsNothing);
    });

    testWidgets('the frame\'s crop lines up its part of the photo and zooms about it', (tester) async {
      const shown = Frame(
        id: 1,
        name: 'A',
        widthMm: 100,
        heightMm: 100,
        photoAssignedAt: 't1',
        photoCrop: PhotoCrop(zoom: 3, x: 0.5, y: -1),
      );
      await pumpCropped(tester, shown);
      expect(image(tester).alignment, const Alignment(0.5, -1));
      final transform = tester.widget<Transform>(zoom);
      expect(transform.alignment, const Alignment(0.5, -1));
      expect(transform.transform.getMaxScaleOnAxis(), closeTo(3, 1e-9));
      // Drawn inside the box, not over its neighbours.
      expect(find.ancestor(of: zoom, matching: find.byType(ClipRect)), findsWidgets);
    });

    testWidgets('a crop being chosen wins over the frame\'s', (tester) async {
      await pumpCropped(tester, frame(), crop: const PhotoCrop(zoom: 2, x: -1));
      expect(image(tester).alignment, const Alignment(-1, 0));
      expect(tester.widget<Transform>(zoom).transform.getMaxScaleOnAxis(), closeTo(2, 1e-9));
    });
  });
}
