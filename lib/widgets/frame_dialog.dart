import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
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

/// Creates or edits a frame: name, outer size (typed in inches or cm), its
/// photo opening if known, and which set it hangs in. Pass [frame] to edit it (adds a Delete button),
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

  /// Black and white (true), colour (false), or null: as its set.
  late bool? _blackAndWhite = widget.frame?.blackAndWhite;
  late final _name = TextEditingController(text: widget.frame?.name ?? '');

  /// Exact sizes behind the width/height fields while they still show them
  /// (the frame's own size, or a unit conversion of it). Lets a unit switch
  /// convert them instead of reinterpreting "8" in as 8 cm, and lets saving
  /// an untouched field keep the exact size rather than its rounded text.
  late final _width = _LengthField(widget.frame?.widthMm, _unit, context.l10n.decimalSeparator);
  late final _height = _LengthField(widget.frame?.heightMm, _unit, context.l10n.decimalSeparator);
  late final _openingWidth = _LengthField(widget.frame?.openingWidthMm, _unit, context.l10n.decimalSeparator);
  late final _openingHeight = _LengthField(widget.frame?.openingHeightMm, _unit, context.l10n.decimalSeparator);

  List<_LengthField> get _lengths => [_width, _height, _openingWidth, _openingHeight];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The language can change while the dialog is open.
    final separator = context.l10n.decimalSeparator;
    for (final field in _lengths) {
      field.useDecimalSeparator(separator, _unit);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    for (final field in _lengths) {
      field.dispose();
    }
    super.dispose();
  }

  String? _validateLength(String? text) {
    final l10n = context.l10n;
    final value = _LengthField.parse(text ?? '');
    if (value == null || value <= 0) return l10n.enterSize;
    if (_unit.toMm(value) > _maxSizeMm) {
      return l10n.atMostSize(l10n.lengthNumber(_unit, _maxSizeMm), l10n.unitLabel(_unit));
    }
    return null;
  }

  /// The "as its set" choice, saying what that means for the set chosen
  /// above (colour without a set).
  String _followsSetLabel(AppLocalizations l10n) {
    final set = widget.sets.where((s) => s.id == _setId).firstOrNull;
    final grey = set?.blackAndWhite ?? false;
    final style = grey ? l10n.photoBlackAndWhiteLower : l10n.photoColorLower;
    return set == null ? l10n.photoColorDefault(style) : l10n.photoColorAsSet(style);
  }

  /// Whether the opening was left out (both sides empty).
  bool get _noOpening =>
      _openingWidth.controller.text.trim().isEmpty && _openingHeight.controller.text.trim().isEmpty;

  /// An opening side: optional, but both or neither, and at most the
  /// frame's side ([outer]).
  String? _validateOpening(_LengthField opening, _LengthField outer) {
    if (_noOpening) return null;
    final l10n = context.l10n;
    final text = opening.controller.text;
    if (text.trim().isEmpty) return l10n.openingBothSides;
    final error = _validateLength(text);
    if (error != null) return error;
    // Exact sizes when untouched, so a shown (rounded) size never looks
    // larger than the frame it was.
    final openingMm = opening.mm(_unit)!;
    final outerMm = outer.mm(_unit);
    // A hair over still counts as the whole frame: sizes are shown rounded
    // to 2 decimals, up to 0.005 in (0.127 mm) off. Same as the backend.
    if (outerMm != null && openingMm > outerMm + openingToleranceMm) return l10n.openingTooLarge;
    return null;
  }

  void _changeUnit(LengthUnit unit) {
    setState(() {
      for (final field in _lengths) {
        field.convert(from: _unit, to: unit);
      }
      _unit = unit;
    });
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final widthMm = _width.mm(_unit)!;
    final heightMm = _height.mm(_unit)!;
    Navigator.pop(
      context,
      FrameDialogResult.saved(
        FrameDraft(
          name: _name.text.trim(),
          widthMm: widthMm,
          heightMm: heightMm,
          unit: _unit,
          setId: _setId,
          blackAndWhite: _blackAndWhite,
          // Never a hair over the frame (see _validateOpening).
          openingWidthMm: _noOpening ? null : math.min(_openingWidth.mm(_unit)!, widthMm),
          openingHeightMm: _noOpening ? null : math.min(_openingHeight.mm(_unit)!, heightMm),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.frame != null;
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(editing ? l10n.editFrame : l10n.newFrame),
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
                decoration: InputDecoration(labelText: l10n.nameLabel),
                validator: (text) =>
                    (text ?? '').trim().isEmpty ? l10n.enterName : null,
              ),
              const SizedBox(height: 8),
              Text(l10n.outerSize),
              const SizedBox(height: 8),
              SegmentedButton<LengthUnit>(
                segments: [
                  ButtonSegment(value: LengthUnit.inch, label: Text(l10n.inches)),
                  ButtonSegment(value: LengthUnit.cm, label: Text(l10n.centimeters)),
                ],
                selected: {_unit},
                onSelectionChanged: (selection) => _changeUnit(selection.first),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('frame-width'),
                      controller: _width.controller,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: l10n.widthLabel,
                        suffixText: l10n.unitLabel(_unit),
                      ),
                      validator: _validateLength,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
                    child: Text(l10n.sizeSeparator),
                  ),
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('frame-height'),
                      controller: _height.controller,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: l10n.heightLabel,
                        suffixText: l10n.unitLabel(_unit),
                      ),
                      validator: _validateLength,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(l10n.photoOpening),
              const SizedBox(height: 4),
              Text(l10n.photoOpeningHint, style: Theme.of(context).textTheme.bodySmall),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('frame-opening-width'),
                      controller: _openingWidth.controller,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: l10n.widthLabel,
                        suffixText: l10n.unitLabel(_unit),
                      ),
                      validator: (_) => _validateOpening(_openingWidth, _width),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
                    child: Text(l10n.sizeSeparator),
                  ),
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('frame-opening-height'),
                      controller: _openingHeight.controller,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: l10n.heightLabel,
                        suffixText: l10n.unitLabel(_unit),
                      ),
                      validator: (_) => _validateOpening(_openingHeight, _height),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              InputDecorator(
                decoration: InputDecoration(labelText: l10n.setLabel),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int?>(
                    key: const ValueKey('frame-set'),
                    value: _setId,
                    isExpanded: true,
                    isDense: true,
                    items: [
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text(l10n.noSet),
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
              const SizedBox(height: 16),
              InputDecorator(
                decoration: InputDecoration(labelText: l10n.photoColorLabel),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<bool?>(
                    key: const ValueKey('frame-black-and-white'),
                    value: _blackAndWhite,
                    isExpanded: true,
                    isDense: true,
                    items: [
                      DropdownMenuItem<bool?>(
                        value: null,
                        child: Text(_followsSetLabel(l10n), overflow: TextOverflow.ellipsis),
                      ),
                      DropdownMenuItem<bool?>(value: false, child: Text(l10n.photoColor)),
                      DropdownMenuItem<bool?>(value: true, child: Text(l10n.photoBlackAndWhite)),
                    ],
                    onChanged: (value) => setState(() => _blackAndWhite = value),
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
            child: Text(l10n.delete),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(editing ? l10n.save : l10n.add),
        ),
      ],
    );
  }
}

/// A width or height text field that remembers the exact millimetres it was
/// filled with, until the user types over it.
class _LengthField {
  _LengthField(this._exactMm, LengthUnit unit, this._decimalSeparator)
      : controller = TextEditingController(
          text: _exactMm == null ? '' : unit.formatNumber(_exactMm, decimalSeparator: _decimalSeparator),
        );

  final TextEditingController controller;
  double? _exactMm;

  /// How sizes are shown: "12.7" in English, "12,7" in French.
  String _decimalSeparator;

  /// Shows sizes with [separator] from now on - an untouched size too.
  void useDecimalSeparator(String separator, LengthUnit unit) {
    if (separator == _decimalSeparator) return;
    final untouched = _untouched(unit);
    _decimalSeparator = separator;
    if (untouched) controller.text = _format(unit, _exactMm!);
  }

  String _format(LengthUnit unit, double mm) => unit.formatNumber(mm, decimalSeparator: _decimalSeparator);

  /// Accepts "8", "12.5" and "12,5".
  static double? parse(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  /// Whether the field still shows [_exactMm] (the user hasn't edited it).
  bool _untouched(LengthUnit unit) =>
      _exactMm != null && controller.text == _format(unit, _exactMm!);

  /// On a unit switch: re-show an untouched size in the new unit. A number
  /// the user typed is left as is - it's read in the new unit.
  void convert({required LengthUnit from, required LengthUnit to}) {
    if (_untouched(from)) {
      controller.text = _format(to, _exactMm!);
      return;
    }
    _exactMm = null;
  }

  /// The size in millimetres: exact when untouched, else the typed number.
  double? mm(LengthUnit unit) {
    if (_untouched(unit)) return _exactMm;
    final value = parse(controller.text);
    return value == null ? null : unit.toMm(value);
  }

  void dispose() => controller.dispose();
}
