import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Which one-time hints the user no longer needs, kept on this device next
/// to the backend connection and the language (see LanguageSetting).
class HintStore {
  const HintStore({FlutterSecureStorage? storage}) : _storage = storage ?? const FlutterSecureStorage();

  // Prefixed like the other keys: on the web, apps served from the same
  // origin share one localStorage.
  static const _setHintKey = 'imprimur_set_hint_done';

  final FlutterSecureStorage _storage;

  /// Whether the set screen's "drag to place a frame" hint is done with:
  /// a frame was dragged once. False if it can't be read.
  Future<bool> setHintDone() async {
    try {
      return await _storage.read(key: _setHintKey) == 'true';
    } catch (_) {
      return false;
    }
  }

  /// Hides that hint for good. A failure to save only means it shows again.
  Future<void> doneWithSetHint() async {
    try {
      await _storage.write(key: _setHintKey, value: 'true');
    } catch (_) {}
  }
}
