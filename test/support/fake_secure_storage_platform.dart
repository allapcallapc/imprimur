import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';

/// An in-memory [FlutterSecureStoragePlatform] for tests, so
/// [BackendConnection] (and anything else touching
/// `package:flutter_secure_storage`) can be framed without a real
/// platform channel. Install with
/// `FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform()`.
class FakeSecureStoragePlatform extends FlutterSecureStoragePlatform {
  final Map<String, String> _values = {};

  /// When set, [delete] throws this (e.g. a keystore error) - for every
  /// key, or only those in [failDeletesOf] when that is set.
  Object? failDeletesWith;
  Set<String>? failDeletesOf;

  /// When set, [write] throws this.
  Object? failWritesWith;

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) async {
    if (failWritesWith != null) throw failWritesWith!;
    _values[key] = value;
  }

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) async {
    return _values[key];
  }

  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) async {
    return _values.containsKey(key);
  }

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) async {
    if (failDeletesWith != null && (failDeletesOf?.contains(key) ?? true)) {
      throw failDeletesWith!;
    }
    _values.remove(key);
  }

  @override
  Future<Map<String, String>> readAll({
    required Map<String, String> options,
  }) async {
    return Map.of(_values);
  }

  @override
  Future<void> deleteAll({required Map<String, String> options}) async {
    _values.clear();
  }
}
