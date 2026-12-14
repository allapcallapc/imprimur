import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/models/frame.dart';
import 'package:imprimur/models/frame_set.dart';
import 'package:imprimur/widgets/frame_dialog.dart';

void main() {
  /// Opens the dialog from a button and records what it was closed with.
  Future<List<FrameDialogResult?>> pumpDialog(
    WidgetTester tester, {
    Frame? frame,
    int? initialSetId,
  }) async {
    final results = <FrameDialogResult?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => results.add(
                await showFrameDialog(
                  context,
                  sets: const [
                    FrameSet(id: 1, name: 'Wall'),
                    FrameSet(id: 2, name: 'Grey wall', blackAndWhite: true),
                  ],
                  frame: frame,
                  initialSetId: initialSetId,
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
    return results;
  }

  testWidgets('requires a name and positive sizes', (tester) async {
    final results = await pumpDialog(tester);

    await tester.enterText(find.byKey(const ValueKey('frame-width')), '0');
    await tester.enterText(find.byKey(const ValueKey('frame-height')), 'abc');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a name'), findsOneWidget);
    expect(find.text('Enter a size'), findsNWidgets(2));
    expect(results, isEmpty);
  });

  testWidgets('rejects a size above the maximum, in the chosen unit', (tester) async {
    await pumpDialog(tester);

    await tester.enterText(find.byKey(const ValueKey('frame-name')), 'Huge');
    await tester.tap(find.text('Centimeters'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('frame-width')), '301');
    await tester.enterText(find.byKey(const ValueKey('frame-height')), '20');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(find.text('At most 300 cm'), findsOneWidget);
  });

  testWidgets('returns a draft in millimetres with the pre-selected set', (tester) async {
    final results = await pumpDialog(tester, initialSetId: 1);

    await tester.enterText(find.byKey(const ValueKey('frame-name')), ' Dog ');
    await tester.enterText(find.byKey(const ValueKey('frame-width')), '8');
    await tester.enterText(find.byKey(const ValueKey('frame-height')), '10.5');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    final draft = results.single!.draft!;
    expect(draft.name, 'Dog');
    expect(draft.unit, LengthUnit.inch);
    expect(draft.widthMm, closeTo(203.2, 1e-9));
    expect(draft.heightMm, closeTo(266.7, 1e-9));
    expect(draft.setId, 1);
  });

  testWidgets('edits a frame shown in its own unit, and can clear its set', (tester) async {
    final results = await pumpDialog(
      tester,
      frame: const Frame(
        id: 4,
        name: 'Dog',
        widthMm: 300,
        heightMm: 405,
        unit: LengthUnit.cm,
        setId: 1,
        xMm: 0,
        yMm: 0,
      ),
    );

    expect(find.text('Edit frame'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '30'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '40.5'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('frame-set')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('frame-set')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No set').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final draft = results.single!.draft!;
    expect(draft.unit, LengthUnit.cm);
    expect(draft.widthMm, 300);
    expect(draft.setId, isNull);
  });

  testWidgets('switching unit converts a frame\'s size and keeps it exact', (tester) async {
    final results = await pumpDialog(
      tester,
      frame: const Frame(id: 4, name: 'Dog', widthMm: 209.55, heightMm: 254),
    );
    expect(find.widgetWithText(TextFormField, '8.25'), findsOneWidget);

    await tester.tap(find.text('Centimeters'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, '21'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '25.4'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final draft = results.single!.draft!;
    expect(draft.unit, LengthUnit.cm);
    expect(draft.widthMm, 209.55);
    expect(draft.heightMm, 254);
  });

  testWidgets('switching unit keeps a number the user typed', (tester) async {
    final results = await pumpDialog(tester);

    await tester.enterText(find.byKey(const ValueKey('frame-name')), 'Poster');
    await tester.enterText(find.byKey(const ValueKey('frame-width')), '30');
    await tester.enterText(find.byKey(const ValueKey('frame-height')), '40');
    await tester.tap(find.text('Centimeters'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    final draft = results.single!.draft!;
    expect(draft.widthMm, 300);
    expect(draft.heightMm, 400);
  });

  testWidgets('Delete closes with a delete request', (tester) async {
    final results = await pumpDialog(
      tester,
      frame: const Frame(id: 4, name: 'Dog', widthMm: 100, heightMm: 100),
    );

    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(results.single!.delete, isTrue);
    expect(results.single!.draft, isNull);
  });

  testWidgets('Cancel closes with nothing', (tester) async {
    final results = await pumpDialog(tester);

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(results.single, isNull);
  });

  group('photo opening', () {
    Future<void> fillFrame(WidgetTester tester, {String width = '11', String height = '14'}) async {
      await tester.enterText(find.byKey(const ValueKey('frame-name')), 'Matted');
      await tester.enterText(find.byKey(const ValueKey('frame-width')), width);
      await tester.enterText(find.byKey(const ValueKey('frame-height')), height);
    }

    Future<void> enterOpening(WidgetTester tester, String width, String height) async {
      await tester.enterText(find.byKey(const ValueKey('frame-opening-width')), width);
      await tester.enterText(find.byKey(const ValueKey('frame-opening-height')), height);
    }

    Future<void> add(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
    }

    testWidgets('is optional', (tester) async {
      final results = await pumpDialog(tester);
      await fillFrame(tester);
      await add(tester);

      final draft = results.single!.draft!;
      expect(draft.openingWidthMm, isNull);
      expect(draft.openingHeightMm, isNull);
    });

    testWidgets('is saved in millimetres, in the frame\'s unit', (tester) async {
      final results = await pumpDialog(tester);
      await fillFrame(tester);
      await enterOpening(tester, '8', '10,5');
      await add(tester);

      final draft = results.single!.draft!;
      expect(draft.openingWidthMm, closeTo(203.2, 1e-9));
      expect(draft.openingHeightMm, closeTo(266.7, 1e-9));
    });

    testWidgets('needs both sides, or neither', (tester) async {
      final results = await pumpDialog(tester);
      await fillFrame(tester);
      await enterOpening(tester, '8', '');
      await add(tester);

      expect(find.text('Enter both sides, or neither'), findsOneWidget);
      expect(results, isEmpty);
    });

    testWidgets('must fit inside the frame, and may be the whole frame', (tester) async {
      final results = await pumpDialog(tester);
      await fillFrame(tester);
      await enterOpening(tester, '11.5', '14');
      await add(tester);
      expect(find.text('Larger than the frame'), findsOneWidget);
      expect(results, isEmpty);

      await enterOpening(tester, '11', '14');
      await add(tester);
      expect(results.single!.draft!.openingWidthMm, closeTo(279.4, 1e-9));
    });

    testWidgets('of a frame being edited is shown, converted with the unit, and kept exact', (tester) async {
      final results = await pumpDialog(
        tester,
        frame: const Frame(
          id: 4,
          name: 'Matted',
          widthMm: 279.4,
          heightMm: 355.6,
          openingWidthMm: 190.5,
          openingHeightMm: 241.3,
        ),
      );
      expect(find.widgetWithText(TextFormField, '7.5'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '9.5'), findsOneWidget);

      await tester.tap(find.text('Centimeters'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, '19.1'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      final draft = results.single!.draft!;
      expect(draft.openingWidthMm, 190.5);
      expect(draft.openingHeightMm, 241.3);
    });

    testWidgets('an untouched opening the size of the frame stays valid in another unit', (tester) async {
      final results = await pumpDialog(
        tester,
        frame: const Frame(
          id: 4,
          name: 'Full',
          widthMm: 100,
          heightMm: 100,
          unit: LengthUnit.cm,
          openingWidthMm: 100,
          openingHeightMm: 100,
        ),
      );
      // 100 mm shows as 3.94 in, which reads back as 100.076 mm.
      await tester.tap(find.text('Inches'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.text('Larger than the frame'), findsNothing);
      expect(results.single!.draft!.openingWidthMm, 100);
    });

    testWidgets('typed as the frame\'s shown (rounded) size is the whole frame', (tester) async {
      final results = await pumpDialog(
        tester,
        frame: const Frame(id: 4, name: 'Shown', widthMm: 100, heightMm: 100, unit: LengthUnit.cm),
      );
      await tester.tap(find.text('Inches'));
      await tester.pumpAndSettle();
      // The frame now reads 3.94 in (100.076 mm); typing that is not larger.
      await enterOpening(tester, '3.94', '3.94');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.text('Larger than the frame'), findsNothing);
      expect(results.single!.draft!.openingWidthMm, 100);
    });

    testWidgets('can be cleared', (tester) async {
      final results = await pumpDialog(
        tester,
        frame: const Frame(
          id: 4,
          name: 'Matted',
          widthMm: 279.4,
          heightMm: 355.6,
          openingWidthMm: 190.5,
          openingHeightMm: 241.3,
        ),
      );
      await enterOpening(tester, '', '');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      final draft = results.single!.draft!;
      expect(draft.openingWidthMm, isNull);
      expect(draft.toJson(), containsPair('openingWidthMm', null));
    });
  });

  group('photo colour', () {
    final choice = find.byKey(const ValueKey('frame-black-and-white'));

    Future<void> choose(WidgetTester tester, Finder dropdown, String option) async {
      await tester.ensureVisible(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    testWidgets('follows the set by default, saying what that means for the set chosen', (tester) async {
      final results = await pumpDialog(tester);
      expect(find.text('Default (color)'), findsOneWidget);

      await choose(tester, find.byKey(const ValueKey('frame-set')), 'Grey wall');
      expect(find.text('As its set (black and white)'), findsOneWidget);
      await choose(tester, find.byKey(const ValueKey('frame-set')), 'Wall');
      expect(find.text('As its set (color)'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('frame-name')), 'Plain');
      await tester.enterText(find.byKey(const ValueKey('frame-width')), '8');
      await tester.enterText(find.byKey(const ValueKey('frame-height')), '10');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      expect(results.single!.draft!.blackAndWhite, isNull);
    });

    testWidgets('a frame can choose color or black and white itself, or go back to its set', (tester) async {
      final results = await pumpDialog(
        tester,
        frame: const Frame(id: 4, name: 'Grey', widthMm: 200, heightMm: 250, setId: 2, blackAndWhite: false),
      );
      expect(find.text('Color'), findsOneWidget);

      await choose(tester, choice, 'Black and white');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(results.single!.draft!.blackAndWhite, isTrue);
      expect(results.single!.draft!.toJson()['blackAndWhite'], isTrue);

      results.clear();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await choose(tester, choice, 'As its set (black and white)');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(results.single!.draft!.blackAndWhite, isNull);
    });
  });
}
