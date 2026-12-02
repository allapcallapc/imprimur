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
    Future<Uint8List> load(Frame _) async {
      loads++;
      return onePixelPng;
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
    Future<Uint8List> load(Frame _) async {
      loads++;
      return onePixelPng;
    }

    await pump(tester, FramePhoto(frame: frame(), load: load));
    await pump(tester, FramePhoto(frame: frame(assignedAt: 't2'), load: load));

    expect(loads, 2);
  });

  testWidgets('a failed photo is not retried on rebuilds, only when the frame is reloaded', (tester) async {
    var loads = 0;
    Future<Uint8List> load(Frame _) async {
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
}
