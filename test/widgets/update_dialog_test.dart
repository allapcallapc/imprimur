import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/services/update_service.dart';
import 'package:imprimur/widgets/update_dialog.dart';

void main() {
  tearDown(debugResetUpdateInProgress);

  const update = UpdateInfo(version: '0.4.0', downloadUrl: 'https://example.com/a.apk');

  testWidgets('offers an update only once at a time', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (c) {
        context = c;
        return const SizedBox();
      }),
    ));
    final service = UpdateService();
    addTearDown(service.close);

    // E.g. the check at launch and Settings' both finding the update.
    unawaited(showUpdateAvailableDialog(context, service, update));
    final second = showUpdateAvailableDialog(context, service, update);
    await tester.pumpAndSettle();
    // The second says it showed nothing, so its caller can say why.
    expect(await second, isFalse);
    expect(find.text('Version 0.4.0 is available. Update now?'), findsOneWidget);

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    // Once it's dismissed, it can be offered again.
    unawaited(showUpdateAvailableDialog(context, service, update));
    await tester.pumpAndSettle();
    expect(find.text('Version 0.4.0 is available. Update now?'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
  });
}
