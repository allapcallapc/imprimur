import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/services/language_setting.dart';

import '../support/fake_secure_storage_platform.dart';

/// Secure storage whose reads wait for [release].
class _SlowReads extends FakeSecureStoragePlatform {
  final release = Completer<void>();

  @override
  Future<String?> read({required String key, required Map<String, String> options}) async {
    await release.future;
    return super.read(key: key, options: options);
  }
}

void main() {
  setUp(() => FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform());

  test('follows the device until a language is chosen, and remembers it', () async {
    final setting = LanguageSetting();
    expect(setting.isLoading, isTrue);
    await setting.load();
    expect(setting.isLoading, isFalse);
    expect(setting.locale, isNull);

    await setting.choose(const Locale('fr'));
    final later = LanguageSetting();
    await later.load();
    expect(later.locale, const Locale('fr'));

    await later.choose(null);
    final again = LanguageSetting();
    await again.load();
    expect(again.locale, isNull);
  });

  test('ignores a saved value it has no translation for', () async {
    final storage = FakeSecureStoragePlatform();
    FlutterSecureStoragePlatform.instance = storage;
    await storage.write(key: 'imprimur_language', value: 'de', options: const {});

    final setting = LanguageSetting();
    await setting.load();
    expect(setting.locale, isNull);
  });

  test('a choice made while loading is not undone by the saved one', () async {
    final storage = _SlowReads();
    FlutterSecureStoragePlatform.instance = storage;
    await storage.write(key: 'imprimur_language', value: 'fr', options: const {});

    final setting = LanguageSetting();
    final loading = setting.load();
    await setting.choose(const Locale('en'));
    storage.release.complete();
    await loading;

    expect(setting.locale, const Locale('en'));
    expect(setting.isLoading, isFalse);
  });
}
