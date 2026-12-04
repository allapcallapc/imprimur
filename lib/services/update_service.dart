import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

/// Why an update check couldn't tell whether there's an update.
enum UpdateCheckFailure {
  /// GitHub could not be reached.
  unreachable,

  /// GitHub answered with an error status ([UpdateCheckException.statusCode]).
  httpError,

  /// GitHub's answer wasn't what was expected.
  unreadable,

  /// A newer version ([UpdateCheckException.version]) is out without its APK yet.
  notReady,
}

/// Why [UpdateService.checkForUpdateOrThrow] couldn't tell whether there's
/// an update. The app says it in the user's language (lib/l10n/l10n.dart);
/// [message] is the English for logs.
class UpdateCheckException implements Exception {
  const UpdateCheckException(this.failure, {this.statusCode, this.version});

  final UpdateCheckFailure failure;
  final int? statusCode;
  final String? version;

  String get message => switch (failure) {
        UpdateCheckFailure.unreachable =>
          "Couldn't check for updates: GitHub could not be reached. Check your connection.",
        UpdateCheckFailure.httpError =>
          "Couldn't check for updates: GitHub answered with an error (HTTP $statusCode).",
        UpdateCheckFailure.unreadable => "Couldn't check for updates: GitHub's answer could not be read.",
        UpdateCheckFailure.notReady =>
          'Version $version is out but not ready to download yet. Try again in a few minutes.',
      };

  @override
  String toString() => message;
}

/// A newer release found on GitHub, ready to be downloaded and installed.
class UpdateInfo {
  const UpdateInfo({required this.version, required this.downloadUrl});

  final String version;
  final String downloadUrl;
}

/// Checks GitHub Releases for a newer build than the one currently
/// installed, then downloads and installs it via the system package
/// installer - the sideload equivalent of a Play Store update, since the
/// app is distributed as a GitHub Release APK rather than through the
/// Play Store (see release-apk.yml).
class UpdateService {
  UpdateService({
    http.Client? httpClient,
    Future<Directory> Function()? downloadDirectory,
    this.stallTimeout = const Duration(seconds: 30),
  })  : _httpClient = httpClient ?? http.Client(),
        _downloadDirectory = downloadDirectory ?? getTemporaryDirectory;

  /// How long [downloadAndInstall] waits for the download to start or to
  /// send more before giving up - a dropped connection can otherwise hang
  /// it (and the progress dialog that can't be closed meanwhile) for good.
  final Duration stallTimeout;

  /// Where the APK is downloaded (in an apk_updates folder): the app's
  /// cache, a temporary folder in tests.
  final Future<Directory> Function() _downloadDirectory;

  static const _channel = MethodChannel('com.imprimur/updates');
  static const _repo = 'allapcallapc/imprimur';

  final http.Client _httpClient;

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// A newer release, or null when there's none or the check failed - for
  /// the quiet check at launch, which shouldn't bother anyone with errors.
  Future<UpdateInfo?> checkForUpdate() async {
    try {
      return await checkForUpdateOrThrow();
    } catch (_) {
      return null;
    }
  }

  /// A newer release, or null when the installed version is the latest.
  /// Unlike [checkForUpdate], a check that couldn't be done throws an
  /// [UpdateCheckException] saying why, so "Check for updates" never says
  /// "up to date" when it couldn't tell.
  Future<UpdateInfo?> checkForUpdateOrThrow() async {
    if (!isSupported) return null;
    final http.Response response;
    try {
      response = await _httpClient
          .get(
            Uri.parse('https://api.github.com/repos/$_repo/releases/latest'),
            headers: {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const UpdateCheckException(UpdateCheckFailure.unreachable);
    }
    if (response.statusCode != 200) {
      throw UpdateCheckException(UpdateCheckFailure.httpError, statusCode: response.statusCode);
    }

    final String latestVersion;
    final String? downloadUrl;
    try {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final tag = (json['tag_name'] as String?)?.trim();
      if (tag == null || tag.isEmpty) throw const FormatException('no tag');
      latestVersion = tag.startsWith('v') ? tag.substring(1) : tag;
      final assets = (json['assets'] as List?) ?? [];
      final apkAssets = assets
          .cast<Map<String, dynamic>>()
          .where((a) => (a['name'] as String?)?.endsWith('.apk') ?? false);
      downloadUrl = apkAssets.isEmpty
          ? null
          : apkAssets.first['browser_download_url'] as String?;
    } catch (_) {
      throw const UpdateCheckException(UpdateCheckFailure.unreadable);
    }

    final currentVersion = (await PackageInfo.fromPlatform()).version;
    if (!_isNewer(latestVersion, currentVersion)) return null;
    if (downloadUrl == null) {
      // A release is published as a draft first and its APK attached
      // before it goes public, so this is rare - but it's not "up to date".
      throw UpdateCheckException(UpdateCheckFailure.notReady, version: latestVersion);
    }
    return UpdateInfo(version: latestVersion, downloadUrl: downloadUrl);
  }

  /// Closes the HTTP client; the service can't be used afterwards.
  void close() => _httpClient.close();

  bool _isNewer(String latest, String current) {
    final latestParts = _parseVersion(latest);
    final currentParts = _parseVersion(current);
    for (var i = 0; i < 3; i++) {
      final l = i < latestParts.length ? latestParts[i] : 0;
      final c = i < currentParts.length ? currentParts[i] : 0;
      if (l != c) return l > c;
    }
    return false;
  }

  List<int> _parseVersion(String version) => version
      .split('.')
      .map((part) => int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
      .toList();

  /// Downloads [update]'s APK to the app's cache dir and hands it to the
  /// system package installer. [onProgress] reports 0.0-1.0 when the server
  /// provides a content length (GitHub Releases always does).
  ///
  /// Throws if the download fails, or stalls for [stallTimeout] (a
  /// [TimeoutException]); nothing is installed then, and no APK is left
  /// behind.
  Future<void> downloadAndInstall(
    UpdateInfo update, {
    void Function(double progress)? onProgress,
  }) async {
    final file = await downloadApk(update, onProgress: onProgress);
    await _channel.invokeMethod('installApk', {'filePath': file.path});
  }

  /// The download half of [downloadAndInstall]: the APK file.
  @visibleForTesting
  Future<File> downloadApk(
    UpdateInfo update, {
    void Function(double progress)? onProgress,
  }) async {
    final cacheDir = await _downloadDirectory();
    final apkDir = Directory('${cacheDir.path}/apk_updates');
    if (!await apkDir.exists()) {
      await apkDir.create(recursive: true);
    }
    final file = File('${apkDir.path}/imprimur-update.apk');
    // An earlier download's APK: not kept, whether or not this one works.
    if (await file.exists()) await file.delete();

    final request = http.Request('GET', Uri.parse(update.downloadUrl));
    final sending = _httpClient.send(request);
    final http.StreamedResponse streamedResponse;
    try {
      streamedResponse = await sending.timeout(stallTimeout);
    } on TimeoutException {
      // If it answers after all, close that connection rather than leave
      // it open unread.
      unawaited(sending.then(_discard, onError: (_) {}));
      rethrow;
    }
    if (streamedResponse.statusCode != 200) {
      // Not the APK (e.g. an error page): don't hand it to the installer,
      // nor wait for the rest of it.
      _discard(streamedResponse);
      throw http.ClientException('Download failed (HTTP ${streamedResponse.statusCode})', request.url);
    }
    final total = streamedResponse.contentLength ?? 0;
    var received = 0;

    final sink = file.openWrite();
    try {
      // A gap of [stallTimeout] between chunks fails the download, which
      // also cancels it (closing the connection).
      await streamedResponse.stream.timeout(stallTimeout).map((chunk) {
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total);
        return chunk;
      }).pipe(sink);
    } catch (_) {
      await sink.close().catchError((_) {});
      if (await file.exists()) await file.delete();
      rethrow;
    }
    await sink.close();
    return file;
  }

  /// Stops reading [response], closing its connection.
  static void _discard(http.StreamedResponse response) =>
      unawaited(response.stream.listen(null, onError: (_) {}).cancel());

  Future<bool> isInstallPermissionGranted() async {
    if (!isSupported) return true;
    try {
      final granted = await _channel.invokeMethod<bool>('isInstallPermissionGranted');
      return granted ?? false;
    } catch (e) {
      return false;
    }
  }

  Future<void> openInstallPermissionSettings() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('openInstallPermissionSettings');
    } catch (e) {
      // Ignore - user will see nothing happen and can retry.
    }
  }
}
