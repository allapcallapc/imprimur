// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get cancel => 'Cancel';

  @override
  String get add => 'Add';

  @override
  String get save => 'Save';

  @override
  String get delete => 'Delete';

  @override
  String get retry => 'Retry';

  @override
  String get nameLabel => 'Name';

  @override
  String deleteNamedTitle(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get connectTitle => 'Connect to your Imprimur backend';

  @override
  String get backendUrlLabel => 'Backend URL';

  @override
  String get passphraseLabel => 'Passphrase';

  @override
  String get connectButton => 'Connect';

  @override
  String get connectMissingFields =>
      'Enter both the backend URL and passphrase.';

  @override
  String get connectFailed =>
      'Could not reach an Imprimur backend at that URL with that passphrase.';

  @override
  String get settingsTooltip => 'Settings';

  @override
  String get newSet => 'New set';

  @override
  String get newSetSubtitle => 'A group of frames on one wall';

  @override
  String get newFrame => 'New frame';

  @override
  String get homeEmpty =>
      'No sets yet. Tap + to create a set for one of your walls.';

  @override
  String get setsHeading => 'Sets';

  @override
  String get noSetsYet => 'No sets yet. Tap + to create one.';

  @override
  String get framesWithoutSet => 'Frames without a set';

  @override
  String frameCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count frames',
      one: '1 frame',
    );
    return '$_temp0';
  }

  @override
  String get replacePhoto => 'Replace photo';

  @override
  String get choosePhoto => 'Choose a photo';

  @override
  String get removePhoto => 'Remove photo';

  @override
  String get editFrame => 'Edit frame';

  @override
  String get cropPhoto => 'Crop photo';

  @override
  String get cropHint =>
      'Drag to choose what shows in the opening. Pinch or use the slider to zoom.';

  @override
  String get cropZoom => 'Zoom';

  @override
  String get cropReset => 'Reset';

  @override
  String printResolutionGood(int ppi, String size) {
    return '$ppi pixels per inch printed at $size: sharp.';
  }

  @override
  String printResolutionLow(int ppi, String size) {
    return 'Only $ppi pixels per inch printed at $size: it may look blurry. Zoom out, or choose a larger photo.';
  }

  @override
  String get couldNotOpenPhotos => 'Could not open your photos.';

  @override
  String get uploadingPhoto => 'Uploading the photo…';

  @override
  String removePhotoTitle(String name) {
    return 'Remove the photo from \"$name\"?';
  }

  @override
  String get removePhotoMessage =>
      'The photo moves into the frame\'s history, where you can put it back. The copy in your gallery is kept.';

  @override
  String get remove => 'Remove';

  @override
  String get deleteFrameMessage =>
      'The frame and its photo history are removed for good.';

  @override
  String get addExistingFrame => 'Or add a frame without a set:';

  @override
  String get renameSet => 'Rename set';

  @override
  String get deleteSet => 'Delete set';

  @override
  String get deleteSetMessage => 'Its frames are kept, without a set.';

  @override
  String get addFrameTooltip => 'Add frame';

  @override
  String get setEmpty => 'No frames in this set yet. Tap + to add one.';

  @override
  String get setHint => 'Drag to place a frame, tap it for its photo.';

  @override
  String get enterName => 'Enter a name';

  @override
  String get outerSize => 'Frame size (the print it takes, e.g. 8 × 10)';

  @override
  String get inches => 'Inches';

  @override
  String get centimeters => 'Centimeters';

  @override
  String get widthLabel => 'Width';

  @override
  String get heightLabel => 'Height';

  @override
  String get setLabel => 'Set';

  @override
  String get photoColorLabel => 'Photo';

  @override
  String photoColorAsSet(String style) {
    return 'As its set ($style)';
  }

  @override
  String photoColorDefault(String style) {
    return 'Default ($style)';
  }

  @override
  String get photoColor => 'Color';

  @override
  String get photoBlackAndWhite => 'Black and white';

  @override
  String get photoColorLower => 'color';

  @override
  String get photoBlackAndWhiteLower => 'black and white';

  @override
  String get noSet => 'No set';

  @override
  String get enterSize => 'Enter a size';

  @override
  String atMostSize(String number, String unit) {
    return 'At most $number $unit';
  }

  @override
  String get unitInchShort => 'in';

  @override
  String get unitCmShort => 'cm';

  @override
  String get decimalSeparator => '.';

  @override
  String frameSize(String width, String height, String unit) {
    return '$width × $height $unit';
  }

  @override
  String get sizeSeparator => '×';

  @override
  String get photoOpening => 'Photo opening (optional)';

  @override
  String get photoOpeningHint =>
      'The window the photo shows through, inside the mat if there is one. Leave empty if you don\'t know it yet.';

  @override
  String get openingBothSides => 'Enter both sides, or neither';

  @override
  String get openingTooLarge => 'Larger than the frame';

  @override
  String sizeWithOpening(String size, String opening) {
    return '$size · opening $opening';
  }

  @override
  String get settingsTitle => 'Settings';

  @override
  String get backendHeading => 'Backend';

  @override
  String get notConnected => 'Not connected';

  @override
  String get backendSubtitle => 'Frames, sets and photos are stored here.';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get disconnectTitle => 'Disconnect from the backend?';

  @override
  String get disconnectMessage =>
      'You\'ll need to enter the URL and passphrase again to reconnect.';

  @override
  String get disconnectFailed =>
      'Couldn\'t disconnect: this device\'s secure storage failed. Try again.';

  @override
  String get languageHeading => 'Language';

  @override
  String get languageDevice => 'Device language';

  @override
  String get languageNameEn => 'English';

  @override
  String get languageNameFr => 'Français';

  @override
  String get languageSaveFailed =>
      'The language couldn\'t be saved on this device: it will go back at the next launch.';

  @override
  String get aboutHeading => 'About';

  @override
  String get versionLoading => 'Version…';

  @override
  String version(String version) {
    return 'Version $version';
  }

  @override
  String get versionUnknown => 'unknown';

  @override
  String get checkForUpdates => 'Check for updates';

  @override
  String get upToDate => 'You\'re up to date.';

  @override
  String get updateCheckFailed => 'Couldn\'t check for updates.';

  @override
  String get updateUnreachable =>
      'Couldn\'t check for updates: GitHub could not be reached. Check your connection.';

  @override
  String updateHttpError(int status) {
    return 'Couldn\'t check for updates: GitHub answered with an error (HTTP $status).';
  }

  @override
  String get updateUnreadable =>
      'Couldn\'t check for updates: GitHub\'s answer could not be read.';

  @override
  String updateNotReady(String version) {
    return 'Version $version is out but not ready to download yet. Try again in a few minutes.';
  }

  @override
  String get updateAlreadyInProgress => 'An update is already in progress.';

  @override
  String get updateAvailable => 'Update available';

  @override
  String updateAvailableMessage(String version) {
    return 'Version $version is available. Update now?';
  }

  @override
  String get later => 'Later';

  @override
  String get updateNow => 'Update now';

  @override
  String get installPermissionMessage =>
      'Installing this update requires permission to install unknown apps. Grant it in Settings, then try \"Check for updates\" again.';

  @override
  String get openSettings => 'Open settings';

  @override
  String get downloadingUpdate => 'Downloading update';

  @override
  String get downloadFailed => 'Could not download the update.';

  @override
  String errorWithStatus(String message, int status) {
    return '$message (HTTP $status)';
  }

  @override
  String get errorNetwork =>
      'Couldn\'t reach the backend. Check your connection.';

  @override
  String get errorUnknown => 'Something went wrong.';

  @override
  String get errorLoadFrames => 'Could not load frames.';

  @override
  String get errorAddFrame => 'Could not add the frame.';

  @override
  String get errorSaveFrame => 'Could not save the frame.';

  @override
  String get errorDeleteFrame => 'Could not delete the frame.';

  @override
  String get errorSavePhoto => 'Could not save the photo.';

  @override
  String get errorRemovePhoto => 'Could not remove the photo.';

  @override
  String get errorLoadPhoto => 'Could not load the photo.';

  @override
  String get errorSaveCrop => 'Could not save the crop.';

  @override
  String get errorLoadSets => 'Could not load sets.';

  @override
  String get errorAddSet => 'Could not add the set.';

  @override
  String get errorRenameSet => 'Could not rename the set.';

  @override
  String get errorSaveSet => 'Could not save the set.';

  @override
  String get errorDeleteSet => 'Could not delete the set.';

  @override
  String get errorUnauthorized =>
      'The backend refused the passphrase. Disconnect in Settings and connect again.';

  @override
  String get errorFrameNotFound => 'This frame no longer exists.';

  @override
  String get errorSetNotFound => 'This set no longer exists.';

  @override
  String get errorNameTooLong => 'The name is too long.';

  @override
  String get errorPhotoEmpty => 'The photo is empty.';

  @override
  String get errorPhotoHeic =>
      'HEIC photos aren\'t supported yet. Choose a JPEG, or set your camera to save JPEG.';

  @override
  String get errorPhotoUnsupported =>
      'The photo must be a JPEG, PNG or WebP image.';

  @override
  String errorPhotoTooLarge(int megabytes) {
    return 'The photo must be at most $megabytes MB.';
  }

  @override
  String get errorPhotoChanged =>
      'The frame\'s photo changed meanwhile. Try again.';

  @override
  String get errorPhotoMissing => 'This frame\'s photo is missing.';

  @override
  String get errorOpeningTooLarge =>
      'The photo opening must fit inside the frame.';

  @override
  String get errorFrameChanged => 'The frame changed meanwhile. Try again.';

  @override
  String get printPhotos => 'Print photos';

  @override
  String get printPhoto => 'Print photo';

  @override
  String get printPaper => 'Paper';

  @override
  String get paperLetter => 'Letter';

  @override
  String get paperA4 => 'A4';

  @override
  String get paperPerPhoto => 'Page per photo';

  @override
  String get printHint =>
      'Print at 100% (\"Actual size\"), not \"Fit to page\". Before cutting, measure a photo between its cut marks: it should match the size under it. Each photo is 3 mm (⅛ in) larger than its opening on every side, so no white edge shows.';

  @override
  String printCutSize(String size) {
    return 'Printed $size';
  }

  @override
  String printPpiGood(int ppi) {
    return '$ppi pixels per inch: sharp.';
  }

  @override
  String printPpiLow(int ppi) {
    return 'Only $ppi pixels per inch: it may look blurry.';
  }

  @override
  String printOversized(String paper) {
    return 'Too large for $paper: printed on a page of its own.';
  }

  @override
  String get printNoPhotos =>
      'No photos to print yet. Choose a photo for a frame first.';

  @override
  String createPdf(int pages) {
    String _temp0 = intl.Intl.pluralLogic(
      pages,
      locale: localeName,
      other: '$pages pages',
      one: '1 page',
    );
    return 'Create PDF ($_temp0)';
  }

  @override
  String get creatingPdf => 'Creating the PDF…';

  @override
  String get pdfFailed => 'Couldn\'t create the PDF.';

  @override
  String printLabel(String name, String size) {
    return '$name · $size';
  }

  @override
  String get printWholeFrame => 'Cut to the whole frame';

  @override
  String get printWholeFrameHint =>
      'White around the photo, so the print fills the frame behind its mat, already centred.';

  @override
  String printSelectAll(int selected, int total) {
    return 'All photos ($selected of $total)';
  }

  @override
  String get photoHistory => 'History';

  @override
  String photoHistoryTitle(String name) {
    return 'History: $name';
  }

  @override
  String get photoHistoryEmpty =>
      'No past photos yet. When you replace or remove this frame\'s photo, it moves here.';

  @override
  String photoHistoryPeriod(String from, String to) {
    return '$from – $to';
  }

  @override
  String get putBackPhoto => 'Put back';

  @override
  String get photoPutBack =>
      'Photo put back. The one it replaced is in the history.';

  @override
  String get deleteHistoryPhotoTitle => 'Delete this photo for good?';

  @override
  String get deleteHistoryPhotoMessage =>
      'It\'s removed from the history and can\'t be put back. The copy in your gallery is kept.';

  @override
  String get backToToday => 'Back to today';

  @override
  String get errorLoadHistory => 'Could not load the photo history.';

  @override
  String get errorPutBackPhoto => 'Could not put the photo back.';

  @override
  String get errorDeleteHistoryPhoto =>
      'Could not delete the photo from the history.';

  @override
  String get errorHistoryNotFound => 'This photo is no longer in the history.';

  @override
  String get setHistory => 'History';

  @override
  String get timelineEmpty => 'No photo changes in this set yet.';

  @override
  String get timelineHint =>
      'Slide through each time a photo changed. Frames are shown where they hang now.';

  @override
  String timelineCaption(String date, String changes) {
    return '$date · $changes';
  }

  @override
  String wallChangeAdded(String name) {
    return '$name: new photo';
  }

  @override
  String wallChangeReplaced(String name) {
    return '$name: photo replaced';
  }

  @override
  String wallChangeRemoved(String name) {
    return '$name: photo removed';
  }

  @override
  String semester(String from, String to, String year) {
    return '$from–$to $year';
  }

  @override
  String get printChip => 'Print';

  @override
  String get blackAndWhiteChip => 'B&W';

  @override
  String get editSetTooltip => 'Rename or delete the set';

  @override
  String get blackAndWhitePhotos => 'Black and white photos';
}
