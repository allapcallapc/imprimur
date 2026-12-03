import 'package:flutter/material.dart';
import 'package:imprimur/l10n/app_localizations.dart';

/// A MaterialApp set up like the real one's languages (see lib/main.dart),
/// in [locale] - English unless given.
MaterialApp localizedApp({required Widget home, Locale locale = const Locale('en')}) => MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: home,
    );
