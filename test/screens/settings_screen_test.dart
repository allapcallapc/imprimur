import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:imprimur/screens/settings_screen.dart';
import 'package:imprimur/services/backend_connection.dart';
import 'package:imprimur/services/update_service.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../support/fake_secure_storage_platform.dart';

void main() {
  late BackendConnection connection;

  setUp(() async {
    FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform();
    PackageInfo.setMockInitialValues(
      appName: 'Imprimur',
      packageName: 'com.imprimur.app',
      version: '0.3.0',
      buildNumber: '7',
      buildSignature: '',
    );
    connection = BackendConnection();
    await connection.loadStored();
    await connection.connect(url: 'https://imprimur-api-staging.example.workers.dev', passphrase: 'letmein');
  });

  /// GitHub's "latest release" answer, with an APK for [tag].
  UpdateService updatesAnswering(String tag) => UpdateService(
        httpClient: MockClient((request) async => http.Response(
              jsonEncode({
                'tag_name': tag,
                'assets': [
                  {'name': 'app-release.apk', 'browser_download_url': 'https://example.com/$tag.apk'},
                ],
              }),
              200,
            )),
      );

  /// Pumps a first screen with a button that opens settings, so leaving
  /// settings has somewhere to go back to.
  Future<void> pumpSettings(WidgetTester tester, {UpdateService? updates}) async {
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: connection,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SettingsScreen(updateService: updates ?? updatesAnswering('v0.3.0')),
                  ),
                ),
                child: const Text('home'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the connected backend and the app version', (tester) async {
    await pumpSettings(tester);

    expect(find.text('https://imprimur-api-staging.example.workers.dev'), findsOneWidget);
    expect(find.text('Version 0.3.0'), findsOneWidget);
  });

  testWidgets('disconnects after confirming, back to the first screen', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Disconnect'));
    await tester.pumpAndSettle();
    expect(find.text('Disconnect from the backend?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Disconnect'));
    await tester.pumpAndSettle();

    expect(connection.isConnected, isFalse);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('cancelling keeps the connection', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Disconnect'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(connection.isConnected, isTrue);
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  group('on Android', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    testWidgets('says when the app is up to date', (tester) async {
      await pumpSettings(tester, updates: updatesAnswering('v0.3.0'));

      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();

      expect(find.text("You're up to date."), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('offers a newer release', (tester) async {
      await pumpSettings(tester, updates: updatesAnswering('v0.4.0'));

      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();

      expect(find.text('Version 0.4.0 is available. Update now?'), findsOneWidget);
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      debugDefaultTargetPlatformOverride = null;
    });
  });

  testWidgets('has no update check where updates can\'t be installed (web, desktop)', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await pumpSettings(tester);
    expect(find.text('Check for updates'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}
