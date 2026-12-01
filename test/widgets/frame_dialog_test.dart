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
                  sets: const [FrameSet(id: 1, name: 'Wall')],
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
}
