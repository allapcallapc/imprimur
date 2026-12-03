import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../l10n/app_localizations.dart';

/// The language the user chose in settings, or null to follow the device's
/// (the phone's language on Android, the browser's on the web). Kept on
/// this device, next to the backend connection (see BackendConnection).
class LanguageSetting with ChangeNotifier {
  LanguageSetting({FlutterSecureStorage? storage}) : _storage = storage ?? const FlutterSecureStorage();

  // Prefixed like BackendConnection's keys: on the web, apps served from
  // the same origin share one localStorage.
  static const _key = 'imprimur_language';

  final FlutterSecureStorage _storage;

  Locale? _locale;

  /// The chosen language, or null for the device's - MaterialApp.locale.
  Locale? get locale => _locale;

  /// Languages that can be chosen (the app's translations).
  static List<Locale> get choices => AppLocalizations.supportedLocales;

  /// Reads the saved choice. Until then (and if it can't be read), the
  /// device's language is used.
  Future<void> load() async {
    String? code;
    try {
      code = await _storage.read(key: _key);
    } catch (_) {
      return;
    }
    final saved = _supported(code);
    if (saved == _locale) return;
    _locale = saved;
    notifyListeners();
  }

  /// Switches to [locale] (null: the device's language) right away, then
  /// saves it. Throws if saving fails - the app is still in [locale] until
  /// it's closed.
  Future<void> choose(Locale? locale) async {
    if (locale == _locale) return;
    _locale = locale;
    notifyListeners();
    if (locale == null) {
      await _storage.delete(key: _key);
    } else {
      await _storage.write(key: _key, value: locale.languageCode);
    }
  }

  static Locale? _supported(String? code) {
    for (final locale in choices) {
      if (locale.languageCode == code) return locale;
    }
    return null;
  }
}
