import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../models/frame.dart';
import '../models/photo_history.dart';
import '../models/print_layout.dart';
import '../services/frame_service.dart';
import '../services/update_service.dart';
import 'app_localizations.dart';

export 'app_localizations.dart';

/// The app's UI strings in the user's language: `context.l10n.save`.
/// English and French, from lib/l10n/app_*.arb (see l10n.yaml).
extension L10nContext on BuildContext {
  /// English where no AppLocalizations is set up above [this] - a widget
  /// pumped on its own in a test - rather than a crash.
  AppLocalizations get l10n =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ?? lookupAppLocalizations(const Locale('en'));
}

/// Sizes and errors, said in this language.
extension AppLocalizationsHelpers on AppLocalizations {
  String unitLabel(LengthUnit unit) => switch (unit) {
        LengthUnit.inch => unitInchShort,
        LengthUnit.cm => unitCmShort,
      };

  /// [mm] in [unit], e.g. "12.7" in English, "12,7" in French.
  String lengthNumber(LengthUnit unit, double mm) => unit.formatNumber(mm, decimalSeparator: decimalSeparator);

  /// [frame]'s outer size in its unit, e.g. "8 × 10 in" / "8 × 10 po",
  /// then its photo opening when known: "11 × 14 in · opening 8 × 10 in".
  String sizeOf(Frame frame) {
    final outer = outerSizeOf(frame);
    if (!frame.hasOpening) return outer;
    return sizeWithOpening(outer, _size(frame.unit, frame.openingWidthMm!, frame.openingHeightMm!));
  }

  /// [frame]'s outer size alone, e.g. "8 × 10 in" (the wall's labels).
  String outerSizeOf(Frame frame) => _size(frame.unit, frame.widthMm, frame.heightMm);

  /// The size of [frame]'s photo that shows: its opening, else the whole
  /// frame, e.g. "7.5 × 9.5 in" (printed a little larger: [printSizeOf]).
  String photoSizeOf(Frame frame) {
    final size = frame.photoSizeMm;
    return _size(frame.unit, size.width, size.height);
  }

  /// The size [frame]'s print is cut to (PrintCut.of), e.g. "4.24 × 6.24
  /// in" for the photo and its bleed, "5 × 7 in" for the [wholeFrame].
  String printSizeOf(Frame frame, {bool wholeFrame = false}) {
    final size = PrintCut.of(frame, wholeFrame: wholeFrame).sizeMm;
    return _size(frame.unit, size.width, size.height);
  }

  String _size(LengthUnit unit, double widthMm, double heightMm) =>
      frameSize(lengthNumber(unit, widthMm), lengthNumber(unit, heightMm), unitLabel(unit));

  /// What to tell the user about [error], thrown by a service.
  /// [moment] (a backend ISO 8601 timestamp, or a local day) as a date in
  /// this language, with the year: "Dec 15, 2026", "15 déc. 2026".
  String date(Object moment) => _format(DateFormat.yMMMd, moment);

  /// [moment] as a day without the year: "Dec 15", "15 déc.".
  String shortDate(Object moment) => _format(DateFormat.MMMd, moment);

  String _format(DateFormat Function(String locale) format, Object moment) {
    final time = moment is DateTime ? moment.toLocal() : DateTime.parse(moment as String).toLocal();
    try {
      return format(localeName).format(time);
    } on Exception {
      // No date names loaded for this language (the app's localization
      // delegates load them): a widget pumped on its own in a test.
      return format('en_US').format(time);
    }
  }

  /// [moment]'s half year: "Jul–Dec 2026", "juil.–déc. 2026".
  String semesterLabel(DateTime moment) {
    String month(int m) => _format(DateFormat.MMM, DateTime(moment.year, m));

    final first = moment.month <= 6;
    return semester(month(first ? 1 : 7), month(first ? 6 : 12), '${moment.year}');
  }

  /// What happened to [frameName]'s photo.
  String photoChange(PhotoChange change, String frameName) => switch (change) {
        PhotoChange.added => wallChangeAdded(frameName),
        PhotoChange.replaced => wallChangeReplaced(frameName),
        PhotoChange.removed => wallChangeRemoved(frameName),
      };

  String describeError(Object error) => switch (error) {
        FrameServiceException e => _backendError(e),
        UpdateCheckException e => _updateCheckError(e),
        http.ClientException() || SocketException() || TimeoutException() => errorNetwork,
        _ => errorUnknown,
      };

  String _backendError(FrameServiceException e) {
    // A known code is the whole story; otherwise say what failed.
    final known = switch (e.code) {
      'unauthorized' => errorUnauthorized,
      'frame_not_found' => errorFrameNotFound,
      'set_not_found' => errorSetNotFound,
      'name_too_long' => errorNameTooLong,
      'opening_too_large' => errorOpeningTooLarge,
      'frame_changed' => errorFrameChanged,
      'photo_empty' => errorPhotoEmpty,
      'photo_heic' => errorPhotoHeic,
      'photo_unsupported' => errorPhotoUnsupported,
      'photo_too_large' => errorPhotoTooLarge(FrameService.maxPhotoBytes ~/ (1024 * 1024)),
      'photo_changed' => errorPhotoChanged,
      'photo_missing' => errorPhotoMissing,
      'history_not_found' => errorHistoryNotFound,
      _ => null,
    };
    if (known != null) return known;
    // No code: the backend's own reason is English, so English users get
    // it (it says what to fix); other languages get what failed.
    if (localeName == 'en' && e.message != e.request.failureMessage) {
      return errorWithStatus(e.message, e.statusCode);
    }
    final failed = switch (e.request) {
      FrameRequest.loadFrames => errorLoadFrames,
      FrameRequest.addFrame => errorAddFrame,
      FrameRequest.saveFrame => errorSaveFrame,
      FrameRequest.deleteFrame => errorDeleteFrame,
      FrameRequest.savePhoto => errorSavePhoto,
      FrameRequest.removePhoto => errorRemovePhoto,
      FrameRequest.loadPhoto => errorLoadPhoto,
      FrameRequest.saveCrop => errorSaveCrop,
      FrameRequest.loadHistory => errorLoadHistory,
      FrameRequest.putBackPhoto => errorPutBackPhoto,
      FrameRequest.deleteHistoryPhoto => errorDeleteHistoryPhoto,
      FrameRequest.loadSets => errorLoadSets,
      FrameRequest.addSet => errorAddSet,
      FrameRequest.renameSet => errorRenameSet,
      FrameRequest.saveSet => errorSaveSet,
      FrameRequest.deleteSet => errorDeleteSet,
    };
    return errorWithStatus(failed, e.statusCode);
  }

  String _updateCheckError(UpdateCheckException e) => switch (e.failure) {
        UpdateCheckFailure.unreachable => updateUnreachable,
        UpdateCheckFailure.httpError => updateHttpError(e.statusCode ?? 0),
        UpdateCheckFailure.unreadable => updateUnreadable,
        UpdateCheckFailure.notReady => updateNotReady(e.version ?? ''),
      };
}
