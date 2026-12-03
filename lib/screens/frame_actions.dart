import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/frame.dart';
import '../models/frame_set.dart';
import '../services/frame_service.dart';
import '../services/photo_picker.dart';
import '../widgets/frame_dialog.dart';
import '../widgets/frame_photo.dart';

// Frame create/edit/delete and photo flows shared by the home and set
// screens. Each returns true when something changed on the backend, so the
// caller knows to reload. Errors are shown in a snackbar.

/// What tapping a frame opens: its photo (if any) and what can be done
/// with it - choose or replace the photo, remove it, or edit the frame.
Future<bool> showFrameActions(
  BuildContext context,
  FrameService service,
  PhotoPicker picker,
  List<FrameSet> sets,
  Frame frame,
) async {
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
            subtitle: Text(frame.sizeLabel),
          ),
          if (frame.hasPhoto)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.4,
                ),
                // The frame's shape, so the preview shows roughly what will
                // be visible in it (exact cropping comes with printing).
                // Centred so a tall frame can be narrower than the sheet.
                child: Center(
                  child: AspectRatio(
                    aspectRatio: frame.widthMm / frame.heightMm,
                    child: FramePhoto(frame: frame, load: service.photo),
                  ),
                ),
              ),
            ),
          ListTile(
            leading: const Icon(Icons.add_photo_alternate_outlined),
            title: Text(frame.hasPhoto ? 'Replace photo' : 'Choose a photo'),
            onTap: () => Navigator.pop(context, 'photo'),
          ),
          if (frame.hasPhoto)
            ListTile(
              leading: const Icon(Icons.hide_image_outlined),
              title: const Text('Remove photo'),
              onTap: () => Navigator.pop(context, 'remove-photo'),
            ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Edit frame'),
            onTap: () => Navigator.pop(context, 'edit'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return false;
  return switch (choice) {
    'photo' => choosePhoto(context, service, picker, frame),
    'remove-photo' => removePhoto(context, service, frame),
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
  } catch (e) {
    // E.g. photo access denied, or the file can't be read.
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open your photos: $e')),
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
    builder: (context) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 20),
            Expanded(child: Text('Uploading the photo…')),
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
  final confirmed = await confirm(
    context,
    title: 'Remove the photo from "${frame.name}"?',
    message: 'The photo is deleted from Imprimur. The copy in your gallery is kept.',
    action: 'Remove',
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
    final confirmed = await confirm(
      context,
      title: 'Delete "${frame.name}"?',
      message: 'The frame is removed for good.',
      action: 'Delete',
    );
    if (!confirmed || !context.mounted) return false;
    return runWithSnackbar(context, () => service.deleteFrame(frame.id));
  }
  return runWithSnackbar(context, () => service.updateFrame(frame.id, result.draft!));
}

/// Runs [action]; on failure shows its error in a snackbar. Returns whether
/// it succeeded.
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
        SnackBar(content: Text(e.toString())),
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
          child: const Text('Cancel'),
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
