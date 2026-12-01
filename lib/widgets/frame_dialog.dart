import 'package:flutter/material.dart';

import '../models/frame.dart';
import '../models/frame_set.dart';

/// What the frame dialog was closed with: new/updated fields, or a request
/// to delete the frame.
class FrameDialogResult {
  const FrameDialogResult.saved(FrameDraft this.draft) : delete = false;
  const FrameDialogResult.deleted()
      : draft = null,
        delete = true;

  final FrameDraft? draft;
  final bool delete;
}

/// Largest frame side the backend accepts (see backend/src/index.ts).
const _maxSizeMm = 3000.0;

/// Creates or edits a frame: name, outer size (typed in inches or cm) and
/// which set it hangs in. Pass [frame] to edit it (adds a Delete button),
/// or [initialSetId] to pre-select a set for a new frame.
Future<FrameDialogResult?> showFrameDialog(
  BuildContext context, {
  required List<FrameSet> sets,
  Frame? frame,
  int? initialSetId,
}) {
  return showDialog<FrameDialogResult>(
    context: context,
    builder: (context) => _FrameDialog(
      sets: sets,
      frame: frame,
      initialSetId: frame?.setId ?? initialSetId,
    ),
  );
}

class _FrameDialog extends StatefulWidget {
  const _FrameDialog({required this.sets, this.frame, this.initialSetId});

  final List<FrameSet> sets;
  final Frame? frame;
  final int? initialSetId;

  @override
  State<_FrameDialog> createState() => _FrameDialogState();
}

class _FrameDialogState extends State<_FrameDialog> {
  final _formKey = GlobalKey<FormState>();
  late LengthUnit _unit = widget.frame?.unit ?? LengthUnit.inch;
  late int? _setId = widget.initialSetId;
  late final _name = TextEditingController(text: widget.frame?.name ?? '');
  late final _width = TextEditingController(
    text: widget.frame == null ? '' : _unit.formatNumber(widget.frame!.widthMm),
  );
  late final _height = TextEditingController(
    text: widget.frame == null ? '' : _unit.formatNumber(widget.frame!.heightMm),
  );

  @override
  void dispose() {
    _name.dispose();
    _width.dispose();
    _height.dispose();
    super.dispose();
  }

  /// Accepts "8", "12.5" and "12,5".
  static double? _parse(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  String? _validateLength(String? text) {
    final value = _parse(text ?? '');
    if (value == null || value <= 0) return 'Enter a size';
    if (_unit.toMm(value) > _maxSizeMm) {
      return 'At most ${_unit.formatNumber(_maxSizeMm)} ${_unit.label}';
    }
    return null;
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      FrameDialogResult.saved(
        FrameDraft(
          name: _name.text.trim(),
          widthMm: _unit.toMm(_parse(_width.text)!),
          heightMm: _unit.toMm(_parse(_height.text)!),
          unit: _unit,
          setId: _setId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.frame != null;
    return AlertDialog(
      title: Text(editing ? 'Edit frame' : 'New frame'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const ValueKey('frame-name'),
                controller: _name,
                autofocus: !editing,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: (text) =>
                    (text ?? '').trim().isEmpty ? 'Enter a name' : null,
              ),
              const SizedBox(height: 8),
              const Text('Outer size of the frame'),
              const SizedBox(height: 8),
              SegmentedButton<LengthUnit>(
                segments: const [
                  ButtonSegment(value: LengthUnit.inch, label: Text('Inches')),
                  ButtonSegment(value: LengthUnit.cm, label: Text('Centimeters')),
                ],
                selected: {_unit},
                onSelectionChanged: (selection) =>
                    setState(() => _unit = selection.first),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('frame-width'),
                      controller: _width,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Width',
                        suffixText: _unit.label,
                      ),
                      validator: _validateLength,
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(8, 16, 8, 0),
                    child: Text('×'),
                  ),
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('frame-height'),
                      controller: _height,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Height',
                        suffixText: _unit.label,
                      ),
                      validator: _validateLength,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              InputDecorator(
                decoration: const InputDecoration(labelText: 'Set'),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int?>(
                    key: const ValueKey('frame-set'),
                    value: _setId,
                    isExpanded: true,
                    isDense: true,
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('No set'),
                      ),
                      for (final set in widget.sets)
                        DropdownMenuItem<int?>(
                          value: set.id,
                          child: Text(set.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (value) => setState(() => _setId = value),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (editing)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const FrameDialogResult.deleted()),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Delete'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(editing ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}
