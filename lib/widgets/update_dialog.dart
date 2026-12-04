import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services/update_service.dart';

/// Whether an update is being offered or downloaded somewhere in the app.
bool _updateInProgress = false;

/// Forgets an update flow a test left unfinished, so it can't block the
/// next test's.
@visibleForTesting
void debugResetUpdateInProgress() => _updateInProgress = false;

/// Shows the "update available" prompt and, if the user accepts, walks them
/// through granting the install-unknown-apps permission (if needed) and
/// downloading + installing the update.
///
/// One at a time in the whole app: the check at launch and Settings'
/// "Check for updates" can both find the update, and two downloads would
/// write the same file. While one runs, this returns without showing
/// anything and returns false.
Future<bool> showUpdateAvailableDialog(
  BuildContext context,
  UpdateService updateService,
  UpdateInfo update,
) async {
  if (_updateInProgress) return false;
  _updateInProgress = true;
  try {
    await _offerUpdate(context, updateService, update);
    return true;
  } finally {
    _updateInProgress = false;
  }
}

Future<void> _offerUpdate(
  BuildContext context,
  UpdateService updateService,
  UpdateInfo update,
) async {
  final l10n = context.l10n;
  final shouldUpdate = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.updateAvailable),
      content: Text(l10n.updateAvailableMessage(update.version)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.later),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.updateNow),
        ),
      ],
    ),
  );
  if (shouldUpdate != true || !context.mounted) return;

  final permissionGranted = await updateService.isInstallPermissionGranted();
  if (!permissionGranted) {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.updateAvailable),
        content: Text(l10n.installPermissionMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.later),
          ),
          ElevatedButton(
            onPressed: () async {
              await updateService.openInstallPermissionSettings();
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(l10n.openSettings),
          ),
        ],
      ),
    );
    // Whether or not the permission was granted, there's no reliable signal
    // to resume on once we've handed off to system settings - the user just
    // retries "Check for updates" afterwards.
    return;
  }

  if (!context.mounted) return;
  await _downloadWithProgress(context, updateService, update);
}

Future<void> _downloadWithProgress(
  BuildContext context,
  UpdateService updateService,
  UpdateInfo update,
) async {
  final progress = ValueNotifier<double>(0);
  final navigator = Navigator.of(context, rootNavigator: true);

  // Can't be closed with back while the download runs: leaving the screen
  // underneath (e.g. settings) would close the client it downloads with.
  // Closed below as its own route, never whatever happens to be on top.
  final dialog = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(context.l10n.downloadingUpdate),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (context, value, child) => LinearProgressIndicator(
            value: value > 0 ? value : null,
          ),
        ),
      ),
    ),
  );
  unawaited(navigator.push(dialog));

  try {
    await updateService.downloadAndInstall(
      update,
      onProgress: (p) => progress.value = p,
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.downloadFailed)),
      );
    }
  } finally {
    if (dialog.isActive) navigator.removeRoute(dialog);
    progress.dispose();
  }
}
