import 'package:flutter/material.dart';

import '../models/frame.dart';
import '../models/frame_set.dart';
import '../services/frame_service.dart';
import '../widgets/frame_dialog.dart';

// Frame create/edit/delete flows shared by the home and set screens. Each
// returns true when something changed on the backend, so the caller knows
// to reload. Errors are shown in a snackbar.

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
