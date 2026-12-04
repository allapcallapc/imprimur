import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:imprimur/screens/settings_screen.dart';
import 'package:imprimur/services/backend_connection.dart';
import 'package:imprimur/services/language_setting.dart';
import 'package:imprimur/services/update_service.dart';
import 'package:imprimur/widgets/update_dialog.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../support/fake_secure_storage_platform.dart';
import '../support/localized_app.dart';

void main() {
  late BackendConnection connection;
  late FakeSecureStoragePlatform storage;
  late LanguageSetting language;

  tearDown(debugResetUpdateInProgress);

  setUp(() async {
    storage = FakeSecureStoragePlatform();
    FlutterSecureStoragePlatform.instance = storage;
    PackageInfo.setMockInitialValues(
      appName: 'Imprimur',
      packageName: 'com.imprimur.app',
      version: '0.3.0',
      buildNumber: '7',
      buildSignature: '',
    );
    connection = BackendConnection();
    await connection.loadStored();
    language = LanguageSetting();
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
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: connection),
          ChangeNotifierProvider.value(value: language),
        ],
        child: localizedApp(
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

  testWidgets('says why it couldn\'t disconnect, and stays connected', (tester) async {
    await pumpSettings(tester);
    storage.failDeletesWith = Exception('keystore unavailable');

    await tester.tap(find.widgetWithText(OutlinedButton, 'Disconnect'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Disconnect'));
    await tester.pumpAndSettle();

    expect(find.textContaining("Couldn't disconnect"), findsOneWidget);
    expect(find.textContaining('keystore unavailable'), findsNothing);
    expect(connection.isConnected, isTrue);
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('forgetting the passphrase is enough to disconnect', (tester) async {
    await pumpSettings(tester);
    storage
      ..failDeletesWith = Exception('keystore unavailable')
      ..failDeletesOf = {'imprimur_backend_url'};

    await tester.tap(find.widgetWithText(OutlinedButton, 'Disconnect'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Disconnect'));
    await tester.pumpAndSettle();

    expect(connection.isConnected, isFalse);
    expect(find.byType(SettingsScreen), findsNothing);
  });

  testWidgets('a double tap on Disconnect asks only once', (tester) async {
    await pumpSettings(tester);

    final button = find.widgetWithText(OutlinedButton, 'Disconnect');
    await tester.tap(button);
    await tester.pump();
    await tester.tap(button, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.text('Disconnect from the backend?'), findsOneWidget);
  });

  final android = TargetPlatformVariant.only(TargetPlatform.android);

  Future<void> checkForUpdates(WidgetTester tester, UpdateService updates) async {
    await pumpSettings(tester, updates: updates);
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
  }

  testWidgets('says when the app is up to date', (tester) async {
    await checkForUpdates(tester, updatesAnswering('v0.3.0'));

    expect(find.text("You're up to date."), findsOneWidget);
  }, variant: android);

  testWidgets('offers a newer release', (tester) async {
    await checkForUpdates(tester, updatesAnswering('v0.4.0'));

    expect(find.text('Version 0.4.0 is available. Update now?'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
  }, variant: android);

  testWidgets('says the check failed, rather than "up to date"', (tester) async {
    await checkForUpdates(
      tester,
      UpdateService(httpClient: MockClient((_) async => http.Response('rate limited', 403))),
    );

    expect(find.text("You're up to date."), findsNothing);
    expect(find.textContaining("Couldn't check for updates"), findsOneWidget);
    expect(find.textContaining('HTTP 403'), findsOneWidget);
    // The button is back, to try again.
    expect(find.text('Check for updates'), findsOneWidget);
  }, variant: android);

  testWidgets('says when GitHub can\'t be reached', (tester) async {
    await checkForUpdates(
      tester,
      UpdateService(httpClient: MockClient((_) async => throw http.ClientException('offline'))),
    );

    expect(find.textContaining('GitHub could not be reached'), findsOneWidget);
  }, variant: android);

  testWidgets('a newer release without its APK yet is not "up to date"', (tester) async {
    await checkForUpdates(
      tester,
      UpdateService(httpClient: MockClient((_) async => http.Response(jsonEncode({'tag_name': 'v0.4.0', 'assets': []}), 200))),
    );

    expect(find.textContaining('Version 0.4.0 is out but not ready'), findsOneWidget);
  }, variant: android);

  testWidgets('back doesn\'t interrupt the download, and its end closes only its dialog', (tester) async {
    final download = Completer<void>();
    await checkForUpdates(tester, _SlowDownloadUpdates(download.future));
    await tester.tap(find.text('Update now'));
    // The progress bar spins until the download reports progress, so this
    // never settles: pump past the dialog transitions instead.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Downloading update'), findsOneWidget);

    // Back neither closes the progress dialog nor leaves settings under it.
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Downloading update'), findsOneWidget);
    expect(find.byType(SettingsScreen), findsOneWidget);

    download.complete();
    await tester.pumpAndSettle();
    expect(find.text('Downloading update'), findsNothing);
    expect(find.byType(SettingsScreen), findsOneWidget);
  }, variant: android);

  testWidgets('a failed or stalled download closes its dialog and says so', (tester) async {
    final download = Completer<void>();
    await checkForUpdates(tester, _SlowDownloadUpdates(download.future));
    await tester.tap(find.text('Update now'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Downloading update'), findsOneWidget);

    download.completeError(TimeoutException('no data for 30 s'));
    await tester.pumpAndSettle();

    expect(find.text('Downloading update'), findsNothing);
    expect(find.text('Could not download the update.'), findsOneWidget);
    expect(find.byType(SettingsScreen), findsOneWidget);
  }, variant: android);

  testWidgets('a double tap on "Check for updates" checks once', (tester) async {
    var requests = 0;
    final updates = UpdateService(
      httpClient: MockClient((_) async {
        requests++;
        return http.Response(jsonEncode({'tag_name': 'v0.3.0', 'assets': []}), 200);
      }),
    );
    await pumpSettings(tester, updates: updates);

    final button = find.text('Check for updates');
    await tester.tap(button);
    await tester.tap(button, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(requests, 1);
  }, variant: android);

  testWidgets('has no update check where updates can\'t be installed (web, desktop)', (tester) async {
    await pumpSettings(tester);
    expect(find.text('Check for updates'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('switches the app to the chosen language right away', (tester) async {
    await pumpSettings(tester);
    expect(find.text('Device language'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('language')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Français').last);
    await tester.pumpAndSettle();

    expect(language.locale, const Locale('fr'));
  });

  testWidgets('says when the language can\'t be remembered', (tester) async {
    await pumpSettings(tester);
    storage.failWritesWith = Exception('keystore unavailable');

    await tester.tap(find.byKey(const ValueKey('language')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Français').last);
    await tester.pumpAndSettle();

    // Still switched, for now.
    expect(language.locale, const Locale('fr'));
    expect(find.textContaining("The language couldn't be saved"), findsOneWidget);
  });
}

/// Offers v0.4.0 (permission already granted) and downloads it until
/// [download] completes.
class _SlowDownloadUpdates extends UpdateService {
  _SlowDownloadUpdates(this.download)
      : super(
          httpClient: MockClient((_) async => http.Response(
                jsonEncode({
                  'tag_name': 'v0.4.0',
                  'assets': [
                    {'name': 'app-release.apk', 'browser_download_url': 'https://example.com/a.apk'},
                  ],
                }),
                200,
              )),
        );

  final Future<void> download;

  @override
  Future<bool> isInstallPermissionGranted() async => true;

  @override
  Future<void> downloadAndInstall(UpdateInfo update, {void Function(double progress)? onProgress}) => download;
}
