import 'package:flutter/material.dart';

import '../l10n/l10n.dart';

/// Asks for a single name (a new set, a renamed set). Returns the trimmed
/// name, or null if cancelled or left empty.
Future<String?> showNameDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String initialName = '',
}) async {
  final name = await showDialog<String>(
    context: context,
    builder: (context) => _NameDialog(
      title: title,
      confirmLabel: confirmLabel,
      initialName: initialName,
    ),
  );
  final trimmed = name?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

/// Like [showNameDialog], with a [deleteLabel] button as well (e.g. a
/// set's name, where it can also be deleted). Returns the new name (null
/// if left empty), `delete: true` if that button was pressed, or null if
/// cancelled.
Future<({String? name, bool delete})?> showRenameOrDeleteDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required String deleteLabel,
  required String initialName,
}) async {
  final result = await showDialog<Object>(
    context: context,
    builder: (context) => _NameDialog(
      title: title,
      confirmLabel: confirmLabel,
      initialName: initialName,
      deleteLabel: deleteLabel,
    ),
  );
  if (result == null) return null;
  if (identical(result, _delete)) return (name: null, delete: true);
  final trimmed = (result as String).trim();
  return (name: trimmed.isEmpty ? null : trimmed, delete: false);
}

/// What the dialog returns when its delete button is pressed.
const _delete = Object();

/// Owns its own [TextEditingController] so it's disposed with the dialog's
/// route - disposing it from the caller right after `showDialog` returns
/// would happen while the dialog's exit animation is still using it.
class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.confirmLabel,
    required this.initialName,
    this.deleteLabel,
  });

  final String title;
  final String confirmLabel;
  final String initialName;

  /// A button that closes the dialog with [_delete], if given.
  final String? deleteLabel;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 100,
            decoration: InputDecoration(labelText: context.l10n.nameLabel),
            onSubmitted: (value) => Navigator.pop(context, value),
          ),
          if (widget.deleteLabel case final deleteLabel?)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              onPressed: () => Navigator.pop(context, _delete),
              icon: const Icon(Icons.delete_outline),
              label: Text(deleteLabel),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
