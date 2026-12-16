import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/main.dart';
import 'package:imprimur/screens/connect_screen.dart';
import 'package:imprimur/screens/home_screen.dart';
import 'package:imprimur/screens/set_screen.dart';
import 'package:imprimur/screens/settings_screen.dart';
import 'package:imprimur/services/backend_connection.dart';
import 'package:imprimur/services/language_setting.dart';
import 'package:imprimur/widgets/wall_canvas.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../support/fake_backend.dart';
import '../support/fake_photo_picker.dart';
import '../support/fake_secure_storage_platform.dart';
import '../support/localized_app.dart';
import '../support/photo_finders.dart';

void main() {
  late FakeSecureStoragePlatform storage;

  setUp(() {
    storage = FakeSecureStoragePlatform();
    FlutterSecureStoragePlatform.instance = storage;
    // Settings (opened from home) shows the app version.
    PackageInfo.setMockInitialValues(
      appName: 'Imprimur',
      packageName: 'com.imprimur.app',
      version: '0.3.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  Future<void> pumpHome(
    WidgetTester tester,
    FakeBackend backend, {
    FakePhotoPicker? picker,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final connection = BackendConnection();
    await connection.loadStored();
    await connection.connect(url: 'https://example.com', passphrase: 'letmein');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: connection),
          ChangeNotifierProvider(create: (_) => LanguageSetting()),
        ],
        child: localizedApp(
          locale: locale,
          home: HomeScreen(
            httpClientOverride: backend.client,
            checkForUpdates: false,
            photoPicker: picker ?? FakePhotoPicker(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('lists sets with a preview and the frames without a set', (tester) async {
    await pumpHome(
      tester,
      FakeBackend(
        sets: [
          {'id': 1, 'name': 'Living room wall'},
        ],
        frames: [
          {'id': 2, 'name': 'Big one', 'setId': 1, 'xMm': 0.0, 'yMm': 0.0},
          {'id': 3, 'name': 'Small one', 'setId': 1, 'xMm': 300.0, 'yMm': 0.0},
          {'id': 4, 'name': 'Loose', 'widthMm': 300.0, 'heightMm': 400.0, 'unit': 'cm'},
        ],
      ),
    );

    expect(find.text('Living room wall'), findsOneWidget);
    expect(find.text('2 frames'), findsOneWidget);
    expect(find.byType(WallCanvas), findsOneWidget);
    expect(find.text('Frames without a set'), findsOneWidget);
    expect(find.text('Loose'), findsOneWidget);
    expect(find.text('30 × 40 cm'), findsOneWidget);
  });

  testWidgets('shows an empty state when there is nothing yet', (tester) async {
    await pumpHome(tester, FakeBackend());

    expect(find.textContaining('No sets yet'), findsOneWidget);
  });

  testWidgets('shows the error and a retry button when loading fails', (tester) async {
    final backend = FakeBackend()..failWith = 500;
    await pumpHome(tester, backend);

    // In English, the backend's own reason.
    expect(find.text('Boom (HTTP 500)'), findsOneWidget);

    backend.failWith = null;
    await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
    await tester.pumpAndSettle();

    expect(find.textContaining('No sets yet'), findsOneWidget);
  });

  testWidgets('creates a set and opens it', (tester) async {
    final backend = FakeBackend();
    await pumpHome(tester, backend);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New set'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Gallery wall');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(backend.sets.single['name'], 'Gallery wall');
    expect(find.byType(SetScreen), findsOneWidget);
    expect(find.textContaining('No frames in this set yet'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Gallery wall'), findsOneWidget);
    expect(find.text('0 frames'), findsOneWidget);
  });

  testWidgets('creates a frame without a set, in centimetres', (tester) async {
    final backend = FakeBackend();
    await pumpHome(tester, backend);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New frame'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('frame-name')), 'Hallway');
    await tester.tap(find.text('Centimeters'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('frame-width')), '30');
    await tester.enterText(find.byKey(const ValueKey('frame-height')), '40,5');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    final sent = jsonDecode(backend.requestsTo('POST', '/frames').single.body);
    expect(sent, {
      'name': 'Hallway',
      'widthMm': 300.0,
      'heightMm': 405.0,
      'unit': 'cm',
      'setId': null,
      'openingWidthMm': null,
      'openingHeightMm': null,
      'blackAndWhite': null,
    });
    expect(find.text('30 × 40.5 cm'), findsOneWidget);
  });

  testWidgets('edits a frame without a set', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    await pumpHome(tester, backend);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit frame'));
    await tester.pumpAndSettle();
    expect(find.text('Edit frame'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('frame-name')), 'Renamed');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(backend.requestsTo('PATCH', '/frames/1'), hasLength(1));
    expect(find.text('Renamed'), findsOneWidget);
  });

  testWidgets('deletes a frame after confirming', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    await pumpHome(tester, backend);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit frame'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete "Loose"?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(backend.frames, isEmpty);
    expect(find.text('Loose'), findsNothing);
  });

  testWidgets('shows a snackbar when saving fails', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    await pumpHome(tester, backend);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit frame'));
    await tester.pumpAndSettle();
    backend.failWith = 400;
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('Boom (HTTP 400)'), findsOneWidget);
  });

  testWidgets('assigns a photo to a frame from the gallery', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    await pumpHome(tester, backend, picker: FakePhotoPicker(onePixelPng));
    expect(find.byKey(const ValueKey('photo-1')), findsNothing);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    expect(find.text('Remove photo'), findsNothing);
    await tester.tap(find.text('Choose a photo'));
    await tester.pumpAndSettle();

    expect(backend.requestsTo('PUT', '/frames/1/photo'), hasLength(1));
    expect(backend.photos[1], onePixelPng);
    // Shown as the frame's thumbnail, without downloading it back.
    expect(find.byKey(const ValueKey('photo-1')), findsOneWidget);
    expect(backend.requestsTo('GET', '/frames/1/photo'), isEmpty);
  });

  testWidgets('backing out of the gallery changes nothing', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    final picker = FakePhotoPicker();
    await pumpHome(tester, backend, picker: picker);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose a photo'));
    await tester.pumpAndSettle();

    expect(picker.opened, 1);
    expect(backend.requestsTo('PUT', '/frames/1/photo'), isEmpty);
  });

  testWidgets('draws photos grey as their frame or set says', (tester) async {
    final backend = FakeBackend(
      sets: [
        {'id': 1, 'name': 'Grey wall', 'blackAndWhite': true},
      ],
      frames: [
        {'id': 2, 'name': 'On the wall', 'setId': 1, 'xMm': 0.0, 'yMm': 0.0, 'photoAssignedAt': 't'},
        {'id': 3, 'name': 'Loose grey', 'blackAndWhite': true, 'photoAssignedAt': 't'},
        {'id': 4, 'name': 'Loose color', 'photoAssignedAt': 't'},
      ],
    );
    for (final id in [2, 3, 4]) {
      backend.photos[id] = onePixelPng;
    }
    await pumpHome(tester, backend);

    // The set's preview follows the set; loose frames are color unless
    // they say otherwise.
    expect(greyPhoto(2), findsOneWidget);
    expect(greyPhoto(3), findsOneWidget);
    expect(find.byKey(const ValueKey('photo-4')), findsOneWidget);
    expect(greyPhoto(4), findsNothing);
  });

  testWidgets('replaces and removes a frame\'s photo', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose', 'photoAssignedAt': '2026-12-01T10:00:00.000Z'},
    ]);
    backend.photos[1] = onePixelPng;
    final picker = FakePhotoPicker(Uint8List.fromList([...onePixelPng]));
    await pumpHome(tester, backend, picker: picker);
    expect(find.byKey(const ValueKey('photo-1')), findsOneWidget);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replace photo'));
    await tester.pumpAndSettle();
    expect(backend.requestsTo('PUT', '/frames/1/photo'), hasLength(1));

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(backend.requestsTo('DELETE', '/frames/1/photo'), hasLength(1));
    expect(backend.photos, isEmpty);
    expect(find.byKey(const ValueKey('photo-1')), findsNothing);
  });

  group('photo history', () {
    final older = Uint8List.fromList([...onePixelPng]);

    FakeBackend backendWithHistory() {
      final backend = FakeBackend(frames: [
        {'id': 1, 'name': 'Loose', 'photoAssignedAt': '2026-12-10T10:00:00.000Z'},
      ]);
      backend.photos[1] = onePixelPng;
      backend.addHistory(
        1,
        older,
        assignedAt: '2026-11-15T12:00:00.000Z',
        removedAt: '2026-12-10T10:00:00.000Z',
        photoCrop: {'zoom': 2.0, 'x': 0.0, 'y': 0.0},
      );
      return backend;
    }

    Future<void> openHistory(WidgetTester tester) async {
      await tester.tap(find.text('Loose'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
    }

    testWidgets('lists past photos with when they were in the frame, and puts one back', (tester) async {
      final backend = backendWithHistory();
      await pumpHome(tester, backend);
      await openHistory(tester);

      expect(find.text('History: Loose'), findsOneWidget);
      expect(find.text('Nov 15, 2026 – Dec 10, 2026'), findsOneWidget);
      expect(backend.requestsTo('GET', '/photo-history/1000/photo'), hasLength(1));

      await tester.tap(find.text('Put back'));
      await tester.pumpAndSettle();

      expect(backend.requestsTo('POST', '/photo-history/1000/restore'), hasLength(1));
      expect(backend.frames.single['photoCrop'], {'zoom': 2.0, 'x': 0.0, 'y': 0.0});
      expect(find.text('Photo put back. The one it replaced is in the history.'), findsOneWidget);
      // The photo it replaced is listed now, too.
      expect(find.text('Put back'), findsNWidgets(2));

      await tester.pageBack();
      await tester.pumpAndSettle();
      // Home reloaded the frames.
      expect(backend.requestsTo('GET', '/frames').length, greaterThan(1));
    });

    testWidgets('deletes a past photo after confirming', (tester) async {
      final backend = backendWithHistory();
      await pumpHome(tester, backend);
      await openHistory(tester);

      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this photo for good?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(backend.requestsTo('DELETE', '/photo-history/1000'), hasLength(1));
      expect(backend.history, isEmpty);
      expect(find.textContaining('No past photos yet'), findsOneWidget);
    });

    testWidgets('a replaced photo goes into the history', (tester) async {
      final backend = FakeBackend(frames: [
        {'id': 1, 'name': 'Loose', 'photoAssignedAt': '2026-12-01T10:00:00.000Z'},
      ]);
      backend.photos[1] = onePixelPng;
      await pumpHome(tester, backend, picker: FakePhotoPicker(Uint8List.fromList([...onePixelPng])));
      await openHistory(tester);
      expect(find.textContaining('No past photos yet'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Loose'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace photo'));
      await tester.pumpAndSettle();
      await openHistory(tester);

      expect(find.text('Put back'), findsOneWidget);
    });

    testWidgets('in French', (tester) async {
      await pumpHome(tester, backendWithHistory(), locale: const Locale('fr'));
      await tester.tap(find.text('Loose'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Historique'));
      await tester.pumpAndSettle();

      expect(find.text('Historique : Loose'), findsOneWidget);
      expect(find.text('Du 15 nov. 2026 au 10 déc. 2026'), findsOneWidget);
      expect(find.text('Remettre'), findsOneWidget);
    });
  });

  testWidgets('shows a snackbar when the upload fails', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    await pumpHome(tester, backend, picker: FakePhotoPicker(onePixelPng));

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    backend.failWith = 400;
    await tester.tap(find.text('Choose a photo'));
    await tester.pumpAndSettle();

    expect(find.text('Boom (HTTP 400)'), findsOneWidget);
    expect(find.text('Uploading the photo…'), findsNothing);
  });

  testWidgets('the menu previews the photo in the frame\'s shape, even a tall one', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Tall', 'widthMm': 200.0, 'heightMm': 600.0, 'photoAssignedAt': '2026-12-01T10:00:00.000Z'},
    ]);
    backend.photos[1] = onePixelPng;
    await pumpHome(tester, backend);

    await tester.tap(find.text('Tall'));
    await tester.pumpAndSettle();

    final preview = tester.getSize(find.byKey(const ValueKey('photo-1')).last);
    expect(preview.width / preview.height, closeTo(200 / 600, 0.01));
  });

  testWidgets('says so when the gallery can\'t be opened', (tester) async {
    final backend = FakeBackend(frames: [
      {'id': 1, 'name': 'Loose'},
    ]);
    final picker = FakePhotoPicker()..error = Exception('photo access denied');
    await pumpHome(tester, backend, picker: picker);

    await tester.tap(find.text('Loose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose a photo'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not open your photos'), findsOneWidget);
    expect(backend.requestsTo('PUT', '/frames/1/photo'), isEmpty);
  });

  testWidgets('the settings button opens settings', (tester) async {
    await pumpHome(tester, FakeBackend());

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('https://example.com'), findsOneWidget);
    expect(find.text('Version 0.3.0'), findsOneWidget);
  });

  testWidgets('disconnecting from settings leads back to the connect screen', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    // A saved connection, as after an earlier launch.
    final earlier = BackendConnection();
    await earlier.loadStored();
    await earlier.connect(url: 'https://example.com', passphrase: 'letmein');

    // The whole app, so this goes through its real screen switching.
    await tester.pumpWidget(const ImprimurApp());
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Disconnect'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Disconnect'));
    await tester.pumpAndSettle();

    expect(find.byType(ConnectScreen), findsOneWidget);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.byType(HomeScreen), findsNothing);
  },
      // Not Android: the app checks GitHub for updates at launch there, and
      // a test shouldn't make that real request.
      variant: TargetPlatformVariant.only(TargetPlatform.linux));

  group('in French', () {
    testWidgets('the home screen, sizes with a decimal comma', (tester) async {
      await pumpHome(
        tester,
        locale: const Locale('fr'),
        FakeBackend(
          sets: [
            {'id': 1, 'name': 'Salon'},
          ],
          frames: [
            {'id': 2, 'name': 'Grand', 'setId': 1, 'xMm': 0.0, 'yMm': 0.0},
            {'id': 3, 'name': 'Libre', 'widthMm': 127.0, 'heightMm': 180.0, 'unit': 'cm'},
            {'id': 4, 'name': 'Pouces', 'widthMm': 215.9, 'heightMm': 279.4, 'unit': 'in'},
            {
              'id': 5,
              'name': 'Avec passe-partout',
              'widthMm': 279.4,
              'heightMm': 355.6,
              'openingWidthMm': 190.5,
              'openingHeightMm': 241.3,
            },
          ],
        ),
      );

      expect(find.text('Compositions'), findsOneWidget);
      expect(find.text('1 cadre'), findsOneWidget);
      expect(find.text('Cadres hors composition'), findsOneWidget);
      expect(find.text('12,7 × 18 cm'), findsOneWidget);
      expect(find.text('8,5 × 11 po'), findsOneWidget);
      expect(find.text('11 × 14 po · ouverture 7,5 × 9,5 po'), findsOneWidget);
      expect(find.byTooltip('Paramètres'), findsOneWidget);
    });

    testWidgets('a backend error with a code', (tester) async {
      final backend = FakeBackend(frames: [
        {'id': 1, 'name': 'Libre'},
      ]);
      await pumpHome(tester, backend, picker: FakePhotoPicker(onePixelPng), locale: const Locale('fr'));

      await tester.tap(find.text('Libre'));
      await tester.pumpAndSettle();
      backend
        ..failWith = 400
        ..failCode = 'photo_heic';
      await tester.tap(find.text('Choisir une photo'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Les photos HEIC ne sont pas encore prises en charge'), findsOneWidget);
    });

    testWidgets('a backend error without a code says what failed, not the English reason', (tester) async {
      final backend = FakeBackend(frames: [
        {'id': 1, 'name': 'Libre'},
      ]);
      await pumpHome(tester, backend, picker: FakePhotoPicker(onePixelPng), locale: const Locale('fr'));

      await tester.tap(find.text('Libre'));
      await tester.pumpAndSettle();
      backend.failWith = 400;
      await tester.tap(find.text('Choisir une photo'));
      await tester.pumpAndSettle();

      expect(find.text("Impossible d'enregistrer la photo. (HTTP 400)"), findsOneWidget);
      expect(find.textContaining('Boom'), findsNothing);
    });

    testWidgets('the frame dialog shows and reads sizes with a comma', (tester) async {
      final backend = FakeBackend(frames: [
        {'id': 1, 'name': 'Libre', 'widthMm': 127.0, 'heightMm': 180.0, 'unit': 'cm'},
      ]);
      await pumpHome(tester, backend, locale: const Locale('fr'));

      await tester.tap(find.text('Libre'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Modifier le cadre'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, '12,7'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('frame-height')), '20,5');
      await tester.tap(find.widgetWithText(FilledButton, 'Enregistrer'));
      await tester.pumpAndSettle();

      final saved = jsonDecode(backend.requestsTo('PATCH', '/frames/1').single.body) as Map<String, dynamic>;
      // The untouched width keeps its exact size.
      expect(saved['widthMm'], 127.0);
      expect(saved['heightMm'], closeTo(205, 1e-9));
    });
  });

  group('language', () {
    void pretendDeviceLanguage(WidgetTester tester, List<Locale> locales) {
      tester.platformDispatcher.localesTestValue = locales;
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    }

    testWidgets('follows a French phone', (tester) async {
      pretendDeviceLanguage(tester, const [Locale('fr', 'CA')]);
      await tester.pumpWidget(const ImprimurApp());
      await tester.pumpAndSettle();

      expect(find.text('Connectez-vous à votre serveur Imprimur'), findsOneWidget);
    });

    testWidgets('is English on a phone in a language it has no translation for', (tester) async {
      pretendDeviceLanguage(tester, const [Locale('de', 'DE')]);
      await tester.pumpWidget(const ImprimurApp());
      await tester.pumpAndSettle();

      expect(find.text('Connect to your Imprimur backend'), findsOneWidget);
    });

    testWidgets('can be chosen in settings, and is remembered', (tester) async {
      pretendDeviceLanguage(tester, const [Locale('en', 'US')]);
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final earlier = BackendConnection();
      await earlier.loadStored();
      await earlier.connect(url: 'https://example.com', passphrase: 'letmein');

      await tester.pumpWidget(const ImprimurApp());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Device language'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('language')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Français').last);
      await tester.pumpAndSettle();

      expect(find.text('Paramètres'), findsOneWidget);
      expect(find.text('Français'), findsOneWidget);

      // Next launch: still French, whatever the phone's language.
      final later = LanguageSetting();
      await later.load();
      expect(later.locale, const Locale('fr'));

      // Back to the device's language.
      await tester.tap(find.byKey(const ValueKey('language')));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Langue de l'appareil").last);
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);
      await later.load();
      expect(later.locale, isNull);
    },
        // Not Android: the app checks GitHub for updates at launch there.
        variant: TargetPlatformVariant.only(TargetPlatform.linux));
  });
}
