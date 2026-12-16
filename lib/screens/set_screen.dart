import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/frame.dart';
import '../models/frame_set.dart';
import '../models/photo_history.dart';
import '../services/frame_service.dart';
import '../services/photo_picker.dart';
import '../widgets/frame_photo.dart';
import '../widgets/name_dialog.dart';
import '../widgets/wall_canvas.dart';
import 'frame_actions.dart';
import 'print_screen.dart';

/// One set, drawn to scale like it hangs on the wall, with each frame's
/// photo. Drag a frame to move it (saved on release), tap it to give it a
/// photo or edit it, + to add a new or existing frame. The menu prints the
/// set's photos, shows the wall as it was on a past day (read-only),
/// renames the set, makes its photos black and white, or deletes it.
class SetScreen extends StatefulWidget {
  const SetScreen({
    super.key,
    required this.service,
    required this.set,
    required this.sets,
    this.photoPicker = const PhotoPicker(),
  });

  final FrameService service;
  final FrameSet set;

  /// Every set, for the frame dialog's "Set" picker.
  final List<FrameSet> sets;

  /// Picks a frame's photo from the gallery - a fake one in tests.
  final PhotoPicker photoPicker;

  @override
  State<SetScreen> createState() => _SetScreenState();
}

class _SetScreenState extends State<SetScreen> {
  late FrameSet _set = widget.set;
  late List<FrameSet> _sets = widget.sets;
  List<Frame> _frames = const [];
  bool _loading = true;
  /// Why loading failed, said in the current language when shown.
  Object? _error;

  /// The past day the wall is shown on (null: today, editable), with the
  /// set's photo history.
  DateTime? _pastDay;
  List<PhotoHistoryEntry> _history = const [];

  FrameService get _service => widget.service;

  List<Frame> get _inSet => [
        for (final f in _frames)
          if (f.setId == _set.id) f,
      ];

  List<Frame> get _unassigned => [
        for (final f in _frames)
          if (f.setId == null) f,
      ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final frames = await _service.listFrames();
      if (!mounted) return;
      setState(() {
        _frames = frames;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _move(Frame frame, double xMm, double yMm) async {
    // Shown at its new place right away; put back if saving fails.
    setState(() {
      _frames = [
        for (final f in _frames) f.id == frame.id ? f.movedTo(xMm, yMm) : f,
      ];
    });
    final saved = await runWithSnackbar(
      context,
      () => _service.moveFrame(frame.id, xMm, yMm),
    );
    if (!saved && mounted) {
      setState(() {
        _frames = [
          for (final f in _frames) f.id == frame.id ? frame : f,
        ];
      });
    }
  }

  /// Asks for a day, then shows the wall with the photos it had at the end
  /// of it - read-only, until "Back to today".
  Future<void> _showWallOnDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = await showDatePicker(
      context: context,
      initialDate: _pastDay ?? today,
      firstDate: DateTime(2020),
      lastDate: today,
    );
    if (day == null || !mounted) return;
    List<PhotoHistoryEntry> history = const [];
    final loaded = await runWithSnackbar(
      context,
      () async => history = await _service.photoHistory(setId: _set.id),
    );
    if (!loaded || !mounted) return;
    setState(() {
      _pastDay = day;
      _history = history;
    });
  }

  /// The set's frames as they were at the end of [_pastDay], and a loader
  /// for those photos: current ones from the frame, past ones from the
  /// history.
  ({List<Frame> frames, PhotoLoader load}) _pastWall(DateTime day) {
    // Just before the next midnight, local time.
    final moment = DateTime(day.year, day.month, day.day + 1)
        .subtract(const Duration(milliseconds: 1))
        .toUtc()
        .toIso8601String();
    final entries = <int, PhotoHistoryEntry>{};
    final frames = [
      for (final frame in _inSet)
        () {
          final then = frameAt(frame, _history, moment);
          if (then.entry != null) entries[frame.id] = then.entry!;
          return then.frame;
        }(),
    ];
    return (
      frames: frames,
      load: (frame) {
        final entry = entries[frame.id];
        return entry != null ? _service.historyPhoto(entry) : _service.photo(frame);
      },
    );
  }

  /// The set's photos at their exact size, as a PDF (the print screen).
  Future<void> _print() => showPrintScreen(
        context,
        _service,
        title: _set.name,
        frames: [
          for (final frame in _inSet)
            PrintableFrame(frame, blackAndWhite: frame.showsBlackAndWhite(setDefault: _set.blackAndWhite)),
        ],
      );

  Future<void> _openFrame(Frame frame) async {
    if (await showFrameActions(context, _service, widget.photoPicker, _sets, frame)) {
      await _load();
    }
  }

  Future<void> _add() async {
    final unassigned = _unassigned;
    final l10n = context.l10n;
    Frame? existing;
    if (unassigned.isNotEmpty) {
      final choice = await showModalBottomSheet<Object>(
        context: context,
        builder: (context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                leading: const Icon(Icons.add),
                title: Text(l10n.newFrame),
                onTap: () => Navigator.pop(context, 'new'),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(l10n.addExistingFrame),
              ),
              for (final frame in unassigned)
                ListTile(
                  leading: const Icon(Icons.photo_outlined),
                  title: Text(frame.name),
                  subtitle: Text(l10n.sizeOf(frame)),
                  onTap: () => Navigator.pop(context, frame),
                ),
            ],
          ),
        ),
      );
      if (choice == null || !mounted) return;
      if (choice is Frame) existing = choice;
    }

    final changed = existing != null
        ? await runWithSnackbar(
            context,
            () => _service.assignFrame(existing!.id, _set.id),
          )
        : await createFrame(context, _service, _sets, setId: _set.id);
    if (changed) await _load();
  }

  Future<void> _rename() async {
    final name = await showNameDialog(
      context,
      title: context.l10n.renameSet,
      confirmLabel: context.l10n.save,
      initialName: _set.name,
    );
    if (name == null || !mounted) return;
    try {
      final renamed = await _service.renameSet(_set.id, name);
      if (!mounted) return;
      _replaceSet(renamed);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.describeError(e))));
    }
  }

  /// Whether a change of the set's black-and-white default is being saved:
  /// the menu item waits for it, so two quick taps can't both send the same
  /// value.
  bool _savingBlackAndWhite = false;

  /// Switches the set's default between black and white and colour (its
  /// frames that chose one themselves keep it). Shown at once, and put
  /// back if saving fails.
  Future<void> _toggleBlackAndWhite() async {
    if (_savingBlackAndWhite) return;
    final before = _set;
    _savingBlackAndWhite = true;
    _replaceSet(FrameSet(id: before.id, name: before.name, blackAndWhite: !before.blackAndWhite));
    try {
      final saved = await _service.setBlackAndWhite(before.id, !before.blackAndWhite);
      if (mounted) _replaceSet(saved);
    } catch (e) {
      if (!mounted) return;
      _replaceSet(before);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.describeError(e))));
    } finally {
      _savingBlackAndWhite = false;
    }
  }

  void _replaceSet(FrameSet set) => setState(() {
        _set = set;
        _sets = [for (final s in _sets) s.id == set.id ? set : s];
      });

  Future<void> _delete() async {
    final l10n = context.l10n;
    final confirmed = await confirm(
      context,
      title: l10n.deleteNamedTitle(_set.name),
      message: l10n.deleteSetMessage,
      action: l10n.delete,
    );
    if (!confirmed || !mounted) return;
    final deleted = await runWithSnackbar(context, () => _service.deleteSet(_set.id));
    if (deleted && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(_set.name),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'print') _print();
              if (value == 'wall-on-date') _showWallOnDate();
              if (value == 'rename') _rename();
              if (value == 'black-and-white') _toggleBlackAndWhite();
              if (value == 'delete') _delete();
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'print',
                enabled: !_loading && _error == null && _pastDay == null,
                child: Text(l10n.printPhotos),
              ),
              PopupMenuItem(
                value: 'wall-on-date',
                enabled: !_loading && _error == null && _inSet.isNotEmpty,
                child: Text(l10n.wallOnDate),
              ),
              PopupMenuItem(value: 'rename', child: Text(l10n.renameSet)),
              CheckedPopupMenuItem(
                value: 'black-and-white',
                checked: _set.blackAndWhite,
                enabled: !_savingBlackAndWhite,
                child: Text(l10n.blackAndWhitePhotos),
              ),
              PopupMenuItem(value: 'delete', child: Text(l10n.deleteSet)),
            ],
          ),
        ],
      ),
      floatingActionButton: _pastDay != null ? null : FloatingActionButton(
        onPressed: _loading || _error != null ? null : _add,
        tooltip: l10n.addFrameTooltip,
        child: const Icon(Icons.add),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final l10n = context.l10n;
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.describeError(_error!), textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: Text(l10n.retry)),
            ],
          ),
        ),
      );
    }
    final frames = _inSet;
    if (frames.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            l10n.setEmpty,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final pastDay = _pastDay;
    if (pastDay != null) {
      final wall = _pastWall(pastDay);
      return Column(
        children: [
          MaterialBanner(
            leading: const Icon(Icons.history),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.wallOnDateBanner(l10n.date(pastDay)), style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(l10n.wallOnDateHint),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => setState(() {
                  _pastDay = null;
                  _history = const [];
                }),
                child: Text(l10n.backToToday),
              ),
            ],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: WallCanvas(
                frames: wall.frames,
                loadPhoto: wall.load,
                blackAndWhite: _set.blackAndWhite,
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            l10n.setHint,
            textAlign: TextAlign.center,
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
            child: WallCanvas(
              frames: frames,
              onFrameMoved: _move,
              onFrameTap: _openFrame,
              loadPhoto: _service.photo,
              blackAndWhite: _set.blackAndWhite,
            ),
          ),
        ),
      ],
    );
  }
}
