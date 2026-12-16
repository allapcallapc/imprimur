import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/frame.dart';
import '../l10n/l10n.dart';
import '../models/frame_set.dart';
import '../services/frame_service.dart';
import '../services/photo_picker.dart';
import '../widgets/frame_dialog.dart';
import '../widgets/frame_photo.dart';
import 'crop_screen.dart';
import 'photo_history_screen.dart';
import 'print_screen.dart';

// Frame create/edit/delete and photo flows shared by the home and set
// screens. Each returns true when something changed on the backend, so the
// caller knows to reload. Errors are shown in a snackbar.

/// What tapping a frame opens: its photo (if any) and what can be done
/// with it - choose or replace the photo, crop it, print it, remove it,
/// see the photos it held before, or edit the frame.
Future<bool> showFrameActions(
  BuildContext context,
  FrameService service,
  PhotoPicker picker,
  List<FrameSet> sets,
  Frame frame,
) async {
  final l10n = context.l10n;
  final setDefault = sets.where((s) => s.id == frame.setId).firstOrNull?.blackAndWhite ?? false;
  final blackAndWhite = frame.showsBlackAndWhite(setDefault: setDefault);
  final choice = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(frame.name, style: Theme.of(context).textTheme.titleMedium),
            subtitle: Text(l10n.sizeOf(frame)),
          ),
          if (frame.hasPhoto)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.4,
                ),
                // The opening's shape (else the frame's) and the photo's
                // crop, so the preview shows what will be visible in it.
                // Centred so a tall one can be narrower than the sheet.
                child: Center(
                  child: AspectRatio(
                    aspectRatio: frame.photoAspectRatio,
                    child: FramePhoto(frame: frame, load: service.photo, blackAndWhite: blackAndWhite),
                  ),
                ),
              ),
            ),
          ListTile(
            leading: const Icon(Icons.add_photo_alternate_outlined),
            title: Text(frame.hasPhoto ? l10n.replacePhoto : l10n.choosePhoto),
            onTap: () => Navigator.pop(context, 'photo'),
          ),
          if (frame.hasPhoto)
            ListTile(
              leading: const Icon(Icons.crop),
              title: Text(l10n.cropPhoto),
              onTap: () => Navigator.pop(context, 'crop'),
            ),
          if (frame.hasPhoto)
            ListTile(
              leading: const Icon(Icons.print_outlined),
              title: Text(l10n.printPhoto),
              onTap: () => Navigator.pop(context, 'print'),
            ),
          if (frame.hasPhoto)
            ListTile(
              leading: const Icon(Icons.hide_image_outlined),
              title: Text(l10n.removePhoto),
              onTap: () => Navigator.pop(context, 'remove-photo'),
            ),
          ListTile(
            leading: const Icon(Icons.history),
            title: Text(l10n.photoHistory),
            onTap: () => Navigator.pop(context, 'history'),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(l10n.editFrame),
            onTap: () => Navigator.pop(context, 'edit'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return false;
  return switch (choice) {
    'photo' => choosePhoto(context, service, picker, frame),
    'crop' => showCropScreen(context, service, frame, blackAndWhite: blackAndWhite),
    'print' => showPrintScreen(
        context,
        service,
        title: frame.name,
        frames: [PrintableFrame(frame, blackAndWhite: blackAndWhite)],
      ).then((_) => false),
    'remove-photo' => removePhoto(context, service, frame),
    'history' => showPhotoHistory(context, service, frame, blackAndWhite: blackAndWhite),
    'edit' => editFrame(context, service, sets, frame),
    _ => Future.value(false),
  };
}

/// Picks a photo from the gallery and assigns it to [frame], replacing its
/// photo. Shows a progress dialog while it uploads.
Future<bool> choosePhoto(
  BuildContext context,
  FrameService service,
  PhotoPicker picker,
  Frame frame,
) async {
  final Uint8List? picked;
  try {
    picked = await picker.pick();
  } catch (_) {
    // E.g. photo access denied, or the file can't be read.
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.couldNotOpenPhotos)),
      );
    }
    return false;
  }
  if (picked == null || !context.mounted) return false;
  final bytes = picked;
  // showDialog uses the root navigator, so close the dialog on that one.
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(child: Text(context.l10n.uploadingPhoto)),
          ],
        ),
      ),
    ),
  );
  try {
    return await runWithSnackbar(context, () => service.setPhoto(frame.id, bytes));
  } finally {
    navigator.pop();
  }
}

Future<bool> removePhoto(
  BuildContext context,
  FrameService service,
  Frame frame,
) async {
  final l10n = context.l10n;
  final confirmed = await confirm(
    context,
    title: l10n.removePhotoTitle(frame.name),
    message: l10n.removePhotoMessage,
    action: l10n.remove,
  );
  if (!confirmed || !context.mounted) return false;
  return runWithSnackbar(context, () => service.removePhoto(frame.id));
}

Future<bool> createFrame(
  BuildContext context,
  FrameService service,
  List<FrameSet> sets, {
  int? setId,
}) async {
  final result = await showFrameDialog(context, sets: sets, initialSetId: setId);
  final draft = result?.draft;
  if (draft == null || !context.mounted) return false;
  return runWithSnackbar(context, () => service.addFrame(draft));
}

Future<bool> editFrame(
  BuildContext context,
  FrameService service,
  List<FrameSet> sets,
  Frame frame,
) async {
  final result = await showFrameDialog(context, sets: sets, frame: frame);
  if (result == null || !context.mounted) return false;
  if (result.delete) {
    final l10n = context.l10n;
    final confirmed = await confirm(
      context,
      title: l10n.deleteNamedTitle(frame.name),
      message: l10n.deleteFrameMessage,
      action: l10n.delete,
    );
    if (!confirmed || !context.mounted) return false;
    return runWithSnackbar(context, () => service.deleteFrame(frame.id));
  }
  return runWithSnackbar(context, () => service.updateFrame(frame.id, result.draft!));
}

/// Runs [action]; on failure shows its error in a snackbar, in the user's
/// language. Returns whether it succeeded.
Future<bool> runWithSnackbar(
  BuildContext context,
  Future<Object?> Function() action,
) async {
  try {
    await action();
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.describeError(e))),
      );
    }
    return false;
  }
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
