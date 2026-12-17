import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fr'),
  ];

  /// Closes a dialog without doing anything.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Confirms adding something new (a set, a frame); also the + button tooltip.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// Confirms saving changes.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// Confirms deleting something.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// Tries loading again after an error.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// Label of a name field (set or frame).
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get nameLabel;

  /// Asks before deleting a set or frame.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String deleteNamedTitle(String name);

  /// Heading of the connect screen. The backend is the server the user runs.
  ///
  /// In en, this message translates to:
  /// **'Connect to your Imprimur backend'**
  String get connectTitle;

  /// Label of the backend URL field.
  ///
  /// In en, this message translates to:
  /// **'Backend URL'**
  String get backendUrlLabel;

  /// Label of the passphrase field.
  ///
  /// In en, this message translates to:
  /// **'Passphrase'**
  String get passphraseLabel;

  /// Button that connects to the backend.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connectButton;

  /// Shown when a connect field is empty.
  ///
  /// In en, this message translates to:
  /// **'Enter both the backend URL and passphrase.'**
  String get connectMissingFields;

  /// Shown when the URL/passphrase do not reach a backend.
  ///
  /// In en, this message translates to:
  /// **'Could not reach an Imprimur backend at that URL with that passphrase.'**
  String get connectFailed;

  /// Tooltip of the settings button.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTooltip;

  /// Creates a set (a group of frames hung together on one wall).
  ///
  /// In en, this message translates to:
  /// **'New set'**
  String get newSet;

  /// Explains what a set is.
  ///
  /// In en, this message translates to:
  /// **'A group of frames on one wall'**
  String get newSetSubtitle;

  /// Creates a frame; also the frame dialog title.
  ///
  /// In en, this message translates to:
  /// **'New frame'**
  String get newFrame;

  /// Home screen with nothing in it.
  ///
  /// In en, this message translates to:
  /// **'No sets yet. Tap + to create a set for one of your walls.'**
  String get homeEmpty;

  /// Heading of the list of sets.
  ///
  /// In en, this message translates to:
  /// **'Sets'**
  String get setsHeading;

  /// When there are frames but no sets.
  ///
  /// In en, this message translates to:
  /// **'No sets yet. Tap + to create one.'**
  String get noSetsYet;

  /// Heading of the frames that are in no set.
  ///
  /// In en, this message translates to:
  /// **'Frames without a set'**
  String get framesWithoutSet;

  /// How many frames a set has.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 frame} other{{count} frames}}'**
  String frameCount(int count);

  /// Frame menu: picks another photo.
  ///
  /// In en, this message translates to:
  /// **'Replace photo'**
  String get replacePhoto;

  /// Frame menu: picks a photo for a frame without one.
  ///
  /// In en, this message translates to:
  /// **'Choose a photo'**
  String get choosePhoto;

  /// Frame menu: takes the photo out of the frame.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get removePhoto;

  /// Frame menu item; also the frame dialog title when editing.
  ///
  /// In en, this message translates to:
  /// **'Edit frame'**
  String get editFrame;

  /// Frame menu item, and the title of the screen that chooses which part of the photo shows in the frame's opening.
  ///
  /// In en, this message translates to:
  /// **'Crop photo'**
  String get cropPhoto;

  /// Crop screen: how to move and zoom the photo.
  ///
  /// In en, this message translates to:
  /// **'Drag to choose what shows in the opening. Pinch or use the slider to zoom.'**
  String get cropHint;

  /// Crop screen: label of the zoom slider.
  ///
  /// In en, this message translates to:
  /// **'Zoom'**
  String get cropZoom;

  /// Crop screen: button putting the photo back centred and not zoomed.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get cropReset;

  /// Crop screen: the photo has enough pixels for its print size.
  ///
  /// In en, this message translates to:
  /// **'{ppi} pixels per inch printed at {size}: sharp.'**
  String printResolutionGood(int ppi, String size);

  /// Crop screen: warning that the cropped photo has too few pixels for its print size.
  ///
  /// In en, this message translates to:
  /// **'Only {ppi} pixels per inch printed at {size}: it may look blurry. Zoom out, or choose a larger photo.'**
  String printResolutionLow(int ppi, String size);

  /// When the gallery cannot be opened (e.g. access denied).
  ///
  /// In en, this message translates to:
  /// **'Could not open your photos.'**
  String get couldNotOpenPhotos;

  /// While a photo uploads.
  ///
  /// In en, this message translates to:
  /// **'Uploading the photo…'**
  String get uploadingPhoto;

  /// Asks before removing a frame's photo.
  ///
  /// In en, this message translates to:
  /// **'Remove the photo from \"{name}\"?'**
  String removePhotoTitle(String name);

  /// Explains removing a photo.
  ///
  /// In en, this message translates to:
  /// **'The photo moves into the frame\'s history, where you can put it back. The copy in your gallery is kept.'**
  String get removePhotoMessage;

  /// Confirms removing a photo.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// Explains deleting a frame.
  ///
  /// In en, this message translates to:
  /// **'The frame and its photo history are removed for good.'**
  String get deleteFrameMessage;

  /// Above the frames that can be added to this set.
  ///
  /// In en, this message translates to:
  /// **'Or add a frame without a set:'**
  String get addExistingFrame;

  /// Set menu item and dialog title.
  ///
  /// In en, this message translates to:
  /// **'Rename set'**
  String get renameSet;

  /// Set menu item.
  ///
  /// In en, this message translates to:
  /// **'Delete set'**
  String get deleteSet;

  /// Explains deleting a set.
  ///
  /// In en, this message translates to:
  /// **'Its frames are kept, without a set.'**
  String get deleteSetMessage;

  /// Tooltip of the set screen's + button.
  ///
  /// In en, this message translates to:
  /// **'Add frame'**
  String get addFrameTooltip;

  /// A set with no frames.
  ///
  /// In en, this message translates to:
  /// **'No frames in this set yet. Tap + to add one.'**
  String get setEmpty;

  /// Set screen: one-line hint above the wall, shown until a frame has been dragged once.
  ///
  /// In en, this message translates to:
  /// **'Drag to place a frame, tap it for its photo.'**
  String get setHint;

  /// Name field left empty.
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get enterName;

  /// Above the unit choice and size fields. A frame's size is its nominal size - the print it takes behind the glass, as sold ("an 8 × 10 frame") - not the outside of its moulding; a print cut to the whole frame is this size.
  ///
  /// In en, this message translates to:
  /// **'Frame size (the print it takes, e.g. 8 × 10)'**
  String get outerSize;

  /// Unit choice.
  ///
  /// In en, this message translates to:
  /// **'Inches'**
  String get inches;

  /// Unit choice.
  ///
  /// In en, this message translates to:
  /// **'Centimeters'**
  String get centimeters;

  /// Frame width field.
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get widthLabel;

  /// Frame height field.
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get heightLabel;

  /// Which set the frame hangs in.
  ///
  /// In en, this message translates to:
  /// **'Set'**
  String get setLabel;

  /// Frame dialog: label of the choice between color and black and white for the frame's photo.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get photoColorLabel;

  /// Frame dialog: the photo follows its set's default; style is photoColor or photoBlackAndWhite, lowercase where the language needs it.
  ///
  /// In en, this message translates to:
  /// **'As its set ({style})'**
  String photoColorAsSet(String style);

  /// Frame dialog, for a frame in no set: the photo's default (color).
  ///
  /// In en, this message translates to:
  /// **'Default ({style})'**
  String photoColorDefault(String style);

  /// Frame dialog: the photo shows in color.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get photoColor;

  /// Frame dialog: the photo shows in black and white.
  ///
  /// In en, this message translates to:
  /// **'Black and white'**
  String get photoBlackAndWhite;

  /// photoColor inside photoColorAsSet/photoColorDefault.
  ///
  /// In en, this message translates to:
  /// **'color'**
  String get photoColorLower;

  /// photoBlackAndWhite inside photoColorAsSet/photoColorDefault.
  ///
  /// In en, this message translates to:
  /// **'black and white'**
  String get photoBlackAndWhiteLower;

  /// The frame is in no set.
  ///
  /// In en, this message translates to:
  /// **'No set'**
  String get noSet;

  /// Size field empty or not a positive number.
  ///
  /// In en, this message translates to:
  /// **'Enter a size'**
  String get enterSize;

  /// Size over the largest accepted, e.g. "At most 118.11 in".
  ///
  /// In en, this message translates to:
  /// **'At most {number} {unit}'**
  String atMostSize(String number, String unit);

  /// Short inch unit, after a number.
  ///
  /// In en, this message translates to:
  /// **'in'**
  String get unitInchShort;

  /// Short centimetre unit, after a number.
  ///
  /// In en, this message translates to:
  /// **'cm'**
  String get unitCmShort;

  /// Decimal separator for sizes.
  ///
  /// In en, this message translates to:
  /// **'.'**
  String get decimalSeparator;

  /// A frame's size, e.g. "8 × 10 in".
  ///
  /// In en, this message translates to:
  /// **'{width} × {height} {unit}'**
  String frameSize(String width, String height, String unit);

  /// Between the width and height fields of a size.
  ///
  /// In en, this message translates to:
  /// **'×'**
  String get sizeSeparator;

  /// Frame dialog: heading of the opening size.
  ///
  /// In en, this message translates to:
  /// **'Photo opening (optional)'**
  String get photoOpening;

  /// Explains the photo opening.
  ///
  /// In en, this message translates to:
  /// **'The window the photo shows through, inside the mat if there is one. Leave empty if you don\'t know it yet.'**
  String get photoOpeningHint;

  /// Only one side of the opening is filled in.
  ///
  /// In en, this message translates to:
  /// **'Enter both sides, or neither'**
  String get openingBothSides;

  /// An opening side is larger than the frame.
  ///
  /// In en, this message translates to:
  /// **'Larger than the frame'**
  String get openingTooLarge;

  /// A frame's size and its photo opening, e.g. "11 × 14 in · opening 8 × 10 in".
  ///
  /// In en, this message translates to:
  /// **'{size} · opening {opening}'**
  String sizeWithOpening(String size, String opening);

  /// Settings screen title.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// Settings section about the connected backend.
  ///
  /// In en, this message translates to:
  /// **'Backend'**
  String get backendHeading;

  /// No backend connected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get notConnected;

  /// Under the backend URL.
  ///
  /// In en, this message translates to:
  /// **'Frames, sets and photos are stored here.'**
  String get backendSubtitle;

  /// Disconnects from the backend.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// Asks before disconnecting.
  ///
  /// In en, this message translates to:
  /// **'Disconnect from the backend?'**
  String get disconnectTitle;

  /// Explains disconnecting.
  ///
  /// In en, this message translates to:
  /// **'You\'ll need to enter the URL and passphrase again to reconnect.'**
  String get disconnectMessage;

  /// Disconnecting failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t disconnect: this device\'s secure storage failed. Try again.'**
  String get disconnectFailed;

  /// Settings section to choose the language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageHeading;

  /// Follow the phone's (or browser's) language.
  ///
  /// In en, this message translates to:
  /// **'Device language'**
  String get languageDevice;

  /// English, in English: shown as is in every language, so it can be found whatever language the app is in.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageNameEn;

  /// French, in French: shown as is in every language.
  ///
  /// In en, this message translates to:
  /// **'Français'**
  String get languageNameFr;

  /// Saving the chosen language failed.
  ///
  /// In en, this message translates to:
  /// **'The language couldn\'t be saved on this device: it will go back at the next launch.'**
  String get languageSaveFailed;

  /// Settings section with the version.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutHeading;

  /// While the version is read.
  ///
  /// In en, this message translates to:
  /// **'Version…'**
  String get versionLoading;

  /// The installed version.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String version(String version);

  /// When the version cannot be read.
  ///
  /// In en, this message translates to:
  /// **'unknown'**
  String get versionUnknown;

  /// Checks GitHub for a newer release.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkForUpdates;

  /// No newer release.
  ///
  /// In en, this message translates to:
  /// **'You\'re up to date.'**
  String get upToDate;

  /// The update check failed for an unknown reason.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check for updates.'**
  String get updateCheckFailed;

  /// GitHub could not be reached.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check for updates: GitHub could not be reached. Check your connection.'**
  String get updateUnreachable;

  /// GitHub answered with an error status.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check for updates: GitHub answered with an error (HTTP {status}).'**
  String updateHttpError(int status);

  /// GitHub's answer was not what was expected.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check for updates: GitHub\'s answer could not be read.'**
  String get updateUnreadable;

  /// A newer release has no APK yet.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is out but not ready to download yet. Try again in a few minutes.'**
  String updateNotReady(String version);

  /// Check for updates found one, but another update is already being offered or downloaded.
  ///
  /// In en, this message translates to:
  /// **'An update is already in progress.'**
  String get updateAlreadyInProgress;

  /// Update dialog title.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get updateAvailable;

  /// Offers a newer version.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is available. Update now?'**
  String updateAvailableMessage(String version);

  /// Dismisses the update for now.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get later;

  /// Starts the update.
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get updateNow;

  /// The Android install permission is missing.
  ///
  /// In en, this message translates to:
  /// **'Installing this update requires permission to install unknown apps. Grant it in Settings, then try \"Check for updates\" again.'**
  String get installPermissionMessage;

  /// Opens Android settings for the install permission.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get openSettings;

  /// While the update downloads.
  ///
  /// In en, this message translates to:
  /// **'Downloading update'**
  String get downloadingUpdate;

  /// The update download failed.
  ///
  /// In en, this message translates to:
  /// **'Could not download the update.'**
  String get downloadFailed;

  /// An error with the backend's HTTP status.
  ///
  /// In en, this message translates to:
  /// **'{message} (HTTP {status})'**
  String errorWithStatus(String message, int status);

  /// A request did not reach the backend.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the backend. Check your connection.'**
  String get errorNetwork;

  /// An unexpected error.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong.'**
  String get errorUnknown;

  /// Loading frames failed.
  ///
  /// In en, this message translates to:
  /// **'Could not load frames.'**
  String get errorLoadFrames;

  /// Adding a frame failed.
  ///
  /// In en, this message translates to:
  /// **'Could not add the frame.'**
  String get errorAddFrame;

  /// Saving a frame failed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the frame.'**
  String get errorSaveFrame;

  /// Deleting a frame failed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the frame.'**
  String get errorDeleteFrame;

  /// Uploading a photo failed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the photo.'**
  String get errorSavePhoto;

  /// Removing a photo failed.
  ///
  /// In en, this message translates to:
  /// **'Could not remove the photo.'**
  String get errorRemovePhoto;

  /// Downloading a photo failed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the photo.'**
  String get errorLoadPhoto;

  /// Saving a photo's crop failed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the crop.'**
  String get errorSaveCrop;

  /// Loading sets failed.
  ///
  /// In en, this message translates to:
  /// **'Could not load sets.'**
  String get errorLoadSets;

  /// Adding a set failed.
  ///
  /// In en, this message translates to:
  /// **'Could not add the set.'**
  String get errorAddSet;

  /// Renaming a set failed.
  ///
  /// In en, this message translates to:
  /// **'Could not rename the set.'**
  String get errorRenameSet;

  /// Saving a set's settings (e.g. black and white) failed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the set.'**
  String get errorSaveSet;

  /// Deleting a set failed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the set.'**
  String get errorDeleteSet;

  /// Backend code "unauthorized".
  ///
  /// In en, this message translates to:
  /// **'The backend refused the passphrase. Disconnect in Settings and connect again.'**
  String get errorUnauthorized;

  /// Backend code "frame_not_found".
  ///
  /// In en, this message translates to:
  /// **'This frame no longer exists.'**
  String get errorFrameNotFound;

  /// Backend code "set_not_found".
  ///
  /// In en, this message translates to:
  /// **'This set no longer exists.'**
  String get errorSetNotFound;

  /// Backend code "name_too_long" (over 100 characters).
  ///
  /// In en, this message translates to:
  /// **'The name is too long.'**
  String get errorNameTooLong;

  /// Backend code "photo_empty".
  ///
  /// In en, this message translates to:
  /// **'The photo is empty.'**
  String get errorPhotoEmpty;

  /// Backend code "photo_heic".
  ///
  /// In en, this message translates to:
  /// **'HEIC photos aren\'t supported yet. Choose a JPEG, or set your camera to save JPEG.'**
  String get errorPhotoHeic;

  /// Backend code "photo_unsupported".
  ///
  /// In en, this message translates to:
  /// **'The photo must be a JPEG, PNG or WebP image.'**
  String get errorPhotoUnsupported;

  /// Backend code "photo_too_large".
  ///
  /// In en, this message translates to:
  /// **'The photo must be at most {megabytes} MB.'**
  String errorPhotoTooLarge(int megabytes);

  /// Backend code "photo_changed".
  ///
  /// In en, this message translates to:
  /// **'The frame\'s photo changed meanwhile. Try again.'**
  String get errorPhotoChanged;

  /// Backend code "photo_missing".
  ///
  /// In en, this message translates to:
  /// **'This frame\'s photo is missing.'**
  String get errorPhotoMissing;

  /// Backend code "opening_too_large".
  ///
  /// In en, this message translates to:
  /// **'The photo opening must fit inside the frame.'**
  String get errorOpeningTooLarge;

  /// Backend code "frame_changed": another edit of the frame happened at the same time.
  ///
  /// In en, this message translates to:
  /// **'The frame changed meanwhile. Try again.'**
  String get errorFrameChanged;

  /// Set screen menu and print screen title: make a PDF of the photos at their real size.
  ///
  /// In en, this message translates to:
  /// **'Print photos'**
  String get printPhotos;

  /// Frame menu: make a PDF of this frame's photo at its real size.
  ///
  /// In en, this message translates to:
  /// **'Print photo'**
  String get printPhoto;

  /// Print screen: label of the paper size choice.
  ///
  /// In en, this message translates to:
  /// **'Paper'**
  String get printPaper;

  /// Print screen: US Letter paper (8.5 × 11 in).
  ///
  /// In en, this message translates to:
  /// **'Letter'**
  String get paperLetter;

  /// Print screen: A4 paper.
  ///
  /// In en, this message translates to:
  /// **'A4'**
  String get paperA4;

  /// Print screen: each photo on a page of its own, just large enough (for a print shop).
  ///
  /// In en, this message translates to:
  /// **'Page per photo'**
  String get paperPerPhoto;

  /// Print screen: how to print the PDF so sizes are exact, and how to check them.
  ///
  /// In en, this message translates to:
  /// **'Print at 100% (\"Actual size\"), not \"Fit to page\". Before cutting, measure a photo between its cut marks: it should match the size under it. Each photo is 3 mm (⅛ in) larger than its opening on every side, so no white edge shows.'**
  String get printHint;

  /// Print screen: the size a photo is printed and cut to (its opening plus a little extra).
  ///
  /// In en, this message translates to:
  /// **'Printed {size}'**
  String printCutSize(String size);

  /// Print screen: the photo has enough pixels for its print size.
  ///
  /// In en, this message translates to:
  /// **'{ppi} pixels per inch: sharp.'**
  String printPpiGood(int ppi);

  /// Print screen: warning that the photo has too few pixels for its print size.
  ///
  /// In en, this message translates to:
  /// **'Only {ppi} pixels per inch: it may look blurry.'**
  String printPpiLow(int ppi);

  /// Print screen: the photo doesn't fit the chosen paper, either way round.
  ///
  /// In en, this message translates to:
  /// **'Too large for {paper}: printed on a page of its own.'**
  String printOversized(String paper);

  /// Print screen: none of the frames has a photo.
  ///
  /// In en, this message translates to:
  /// **'No photos to print yet. Choose a photo for a frame first.'**
  String get printNoPhotos;

  /// Print screen button: builds the PDF and opens the share sheet.
  ///
  /// In en, this message translates to:
  /// **'Create PDF ({pages, plural, =1{1 page} other{{pages} pages}})'**
  String createPdf(int pages);

  /// Print screen: shown while the PDF is built.
  ///
  /// In en, this message translates to:
  /// **'Creating the PDF…'**
  String get creatingPdf;

  /// Print screen: building or sharing the PDF failed for another reason than the network or the backend.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the PDF.'**
  String get pdfFailed;

  /// The label printed under each photo in the PDF: the frame's name and the photo's printed size (to check with a ruler).
  ///
  /// In en, this message translates to:
  /// **'{name} · {size}'**
  String printLabel(String name, String size);

  /// Print screen switch: cut each print to its frame's full size, with white around the photo, instead of to the photo alone.
  ///
  /// In en, this message translates to:
  /// **'Cut to the whole frame'**
  String get printWholeFrame;

  /// Print screen: explains the "Cut to the whole frame" switch.
  ///
  /// In en, this message translates to:
  /// **'White around the photo, so the print fills the frame behind its mat, already centred.'**
  String get printWholeFrameHint;

  /// Print screen: the checkbox above the photo list that ticks or unticks them all, with how many are ticked.
  ///
  /// In en, this message translates to:
  /// **'All photos ({selected} of {total})'**
  String printSelectAll(int selected, int total);

  /// Frame menu: opens the photos this frame held before.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get photoHistory;

  /// History screen title.
  ///
  /// In en, this message translates to:
  /// **'History: {name}'**
  String photoHistoryTitle(String name);

  /// History screen: shown when the frame has no past photos.
  ///
  /// In en, this message translates to:
  /// **'No past photos yet. When you replace or remove this frame\'s photo, it moves here.'**
  String get photoHistoryEmpty;

  /// History screen: when a past photo was in the frame (two dates).
  ///
  /// In en, this message translates to:
  /// **'{from} – {to}'**
  String photoHistoryPeriod(String from, String to);

  /// History screen: button that puts a past photo back in its frame (its current photo moves into the history).
  ///
  /// In en, this message translates to:
  /// **'Put back'**
  String get putBackPhoto;

  /// Snackbar after putting a past photo back in its frame.
  ///
  /// In en, this message translates to:
  /// **'Photo put back. The one it replaced is in the history.'**
  String get photoPutBack;

  /// Confirm dialog title: deleting a past photo from the history.
  ///
  /// In en, this message translates to:
  /// **'Delete this photo for good?'**
  String get deleteHistoryPhotoTitle;

  /// Confirm dialog message: deleting a past photo from the history.
  ///
  /// In en, this message translates to:
  /// **'It\'s removed from the history and can\'t be put back. The copy in your gallery is kept.'**
  String get deleteHistoryPhotoMessage;

  /// Set screen: leaves the history timeline, back to the wall as it is.
  ///
  /// In en, this message translates to:
  /// **'Back to today'**
  String get backToToday;

  /// Error: loading a frame's or set's photo history failed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the photo history.'**
  String get errorLoadHistory;

  /// Error: putting a past photo back failed.
  ///
  /// In en, this message translates to:
  /// **'Could not put the photo back.'**
  String get errorPutBackPhoto;

  /// Error: deleting a past photo failed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the photo from the history.'**
  String get errorDeleteHistoryPhoto;

  /// Error: the past photo was deleted (e.g. from another device).
  ///
  /// In en, this message translates to:
  /// **'This photo is no longer in the history.'**
  String get errorHistoryNotFound;

  /// Set screen menu: shows the wall's timeline, each time a photo changed.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get setHistory;

  /// Snackbar: the set's history has nothing to show.
  ///
  /// In en, this message translates to:
  /// **'No photo changes in this set yet.'**
  String get timelineEmpty;

  /// Set screen, history timeline: how it works (frame moves aren't recorded).
  ///
  /// In en, this message translates to:
  /// **'Slide through each time a photo changed. Frames are shown where they hang now.'**
  String get timelineHint;

  /// Set screen, history timeline: the date of the change shown, and what changed.
  ///
  /// In en, this message translates to:
  /// **'{date} · {changes}'**
  String timelineCaption(String date, String changes);

  /// Set screen, history timeline: a frame got a photo.
  ///
  /// In en, this message translates to:
  /// **'{name}: new photo'**
  String wallChangeAdded(String name);

  /// Set screen, history timeline: a frame's photo was replaced (or a past one put back).
  ///
  /// In en, this message translates to:
  /// **'{name}: photo replaced'**
  String wallChangeReplaced(String name);

  /// Set screen, history timeline: a frame's photo was removed.
  ///
  /// In en, this message translates to:
  /// **'{name}: photo removed'**
  String wallChangeRemoved(String name);

  /// Set screen, history timeline: a half year under the slider, e.g. Jul–Dec 2026.
  ///
  /// In en, this message translates to:
  /// **'{from}–{to} {year}'**
  String semester(String from, String to, String year);

  /// Set screen chip: opens the print screen for the set's photos.
  ///
  /// In en, this message translates to:
  /// **'Print'**
  String get printChip;

  /// Set screen chip (on/off), short to fit a phone's width: the set's photos in black and white by default. Its tooltip is blackAndWhitePhotos.
  ///
  /// In en, this message translates to:
  /// **'B&W'**
  String get blackAndWhiteChip;

  /// Tooltip of the set's name in the set screen's title bar: tapping it opens the rename dialog, which can also delete the set.
  ///
  /// In en, this message translates to:
  /// **'Rename or delete the set'**
  String get editSetTooltip;

  /// Tooltip of the set screen's B&W chip: the set's photos in black and white by default.
  ///
  /// In en, this message translates to:
  /// **'Black and white photos'**
  String get blackAndWhitePhotos;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
