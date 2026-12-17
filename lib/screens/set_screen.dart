import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/frame.dart';
import '../models/frame_set.dart';
import '../models/photo_history.dart';
import '../services/frame_service.dart';
import '../services/hint_store.dart';
import '../services/photo_picker.dart';
import '../widgets/frame_photo.dart';
import '../widgets/name_dialog.dart';
import '../widgets/wall_canvas.dart';
import '../widgets/wall_timeline.dart';
import 'frame_actions.dart';
import 'print_screen.dart';

/// One set, drawn to scale like it hangs on the wall, with each frame's
/// photo. Drag a frame to move it (saved on release), tap it to give it a
/// photo or edit it, + to add a new or existing frame. Chips under the
/// title print the set's photos, show its history (the wall at each photo
/// change) and make its photos black and white; tapping its name renames
/// or deletes it.
class SetScreen extends StatefulWidget {
  const SetScreen({
    super.key,
    required this.service,
    required this.set,
    required this.sets,
    this.photoPicker = const PhotoPicker(),
    this.hints = const HintStore(),
  });

  final FrameService service;
  final FrameSet set;

  /// Every set, for the frame dialog's "Set" picker.
  final List<FrameSet> sets;

  /// Picks a frame's photo from the gallery - a fake one in tests.
  final PhotoPicker photoPicker;

  /// Remembers when the "drag to place a frame" hint is no longer needed.
  final HintStore hints;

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

  /// The set's history while it's shown (null: the wall as it is,
  /// editable): its photo history, every change it records, and the index
  /// of the change shown.
  ({List<PhotoHistoryEntry> history, List<WallEvent> events})? _timeline;
  int _event = 0;

  FrameService get _service => widget.service;

  List<Frame> get _inSet => [
        for (final f in _frames)
          if (f.setId == _set.id) f,
      ];

  List<Frame> get _unassigned => [
        for (final f in _frames)
          if (f.setId == null) f,
      ];

  /// Whether the "drag to place a frame" hint shows: until a frame was
  /// dragged once (on this device). Hidden until that's known, so it
  /// doesn't flash.
  bool _showHint = false;

  /// Whether a frame was moved since this screen opened: then the hint is
  /// done with, whatever the saved flag (maybe still being read) says.
  bool _moved = false;

  /// Whether the set's history is being loaded: the History chip waits.
  bool _loadingHistory = false;

  @override
  void initState() {
    super.initState();
    _load();
    widget.hints.setHintDone().then((done) {
      if (mounted && !done && !_moved) setState(() => _showHint = true);
    });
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
    if (saved && !_moved) {
      // They know how now.
      _moved = true;
      widget.hints.doneWithSetHint();
      if (_showHint && mounted) setState(() => _showHint = false);
    }
    if (!saved && mounted) {
      setState(() {
        _frames = [
          for (final f in _frames) f.id == frame.id ? frame : f,
        ];
      });
    }
  }

  /// Shows the set's history: the wall read-only, at each time a photo
  /// changed (the latest first), until "Back to today".
  Future<void> _showHistory() async {
    if (_loadingHistory) return;
    setState(() => _loadingHistory = true);
    List<PhotoHistoryEntry> history = const [];
    final loaded = await runWithSnackbar(
      context,
      () async => history = await _service.photoHistory(setId: _set.id),
    );
    if (!mounted) return;
    setState(() => _loadingHistory = false);
    if (!loaded) return;
    final events = wallEvents(_inSet, history);
    if (events.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.timelineEmpty)),
      );
      return;
    }
    setState(() {
      _timeline = (history: history, events: events);
      _event = events.length - 1;
    });
  }

  /// The set's frames right after [event], and a loader for those photos:
  /// current ones from the frame, past ones from the history.
  ({List<Frame> frames, PhotoLoader load}) _wallAt(WallEvent event, List<PhotoHistoryEntry> history) {
    final entries = <int, PhotoHistoryEntry>{};
    final frames = [
      for (final frame in _inSet)
        () {
          final then = frameAt(frame, history, event.moment);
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

  /// Renames the set, or deletes it (the dialog's Delete button, then a
  /// confirmation).
  Future<void> _editSet() async {
    final l10n = context.l10n;
    final result = await showRenameOrDeleteDialog(
      context,
      title: l10n.renameSet,
      confirmLabel: l10n.save,
      deleteLabel: l10n.deleteSet,
      initialName: _set.name,
    );
    if (result == null || !mounted) return;
    if (result.delete) return _delete();
    final name = result.name;
    if (name == null || name == _set.name) return;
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
  /// the chip waits for it, so two quick taps can't both send the same
  /// value.
  bool _savingBlackAndWhite = false;

  /// Switches the set's default between black and white and colour (its
  /// frames that chose one themselves keep it). Shown at once, and put
  /// back if saving fails.
  Future<void> _toggleBlackAndWhite() async {
    if (_savingBlackAndWhite) return;
    final before = _set;
    setState(() => _savingBlackAndWhite = true);
    _replaceSet(FrameSet(id: before.id, name: before.name, blackAndWhite: !before.blackAndWhite));
    try {
      final saved = await _service.setBlackAndWhite(before.id, !before.blackAndWhite);
      if (mounted) _replaceSet(saved);
    } catch (e) {
      if (!mounted) return;
      _replaceSet(before);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.describeError(e))));
    } finally {
      if (mounted) {
        setState(() => _savingBlackAndWhite = false);
      } else {
        _savingBlackAndWhite = false;
      }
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
        title: Tooltip(
          message: l10n.editSetTooltip,
          child: InkWell(
            key: const ValueKey('set-name'),
            // Not from the read-only history.
            onTap: _timeline != null ? null : _editSet,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: Text(_set.name, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 8),
                  const Icon(Icons.edit_outlined, size: 20),
                ],
              ),
            ),
          ),
        ),
        bottom: _timeline != null ? null : _buildChips(),
      ),
      floatingActionButton: _timeline != null ? null : FloatingActionButton(
        onPressed: _loading || _error != null ? null : _add,
        tooltip: l10n.addFrameTooltip,
        child: const Icon(Icons.add),
      ),
      body: _buildBody(),
    );
  }

  /// What can be done with the set, always in view: print, history, black
  /// and white.
  PreferredSizeWidget _buildChips() {
    final l10n = context.l10n;
    final ready = !_loading && _error == null;
    return PreferredSize(
      preferredSize: const Size.fromHeight(52),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(
          children: [
            ActionChip(
              avatar: const Icon(Icons.print_outlined),
              label: Text(l10n.printChip),
              onPressed: ready ? _print : null,
            ),
            const SizedBox(width: 8),
            ActionChip(
              avatar: const Icon(Icons.history),
              label: Text(l10n.setHistory),
              onPressed: ready && _inSet.isNotEmpty && !_loadingHistory ? _showHistory : null,
            ),
            const SizedBox(width: 8),
            FilterChip(
              avatar: const Icon(Icons.filter_b_and_w_outlined),
              tooltip: l10n.blackAndWhitePhotos,
              label: Text(l10n.blackAndWhiteChip),
              selected: _set.blackAndWhite,
              // Off while a change is saved, so two quick taps can't both
              // send the same value.
              onSelected: _savingBlackAndWhite ? null : (_) => _toggleBlackAndWhite(),
            ),
          ],
        ),
      ),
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
    final timeline = _timeline;
    if (timeline != null) {
      final event = timeline.events[_event];
      final wall = _wallAt(event, timeline.history);
      final names = {for (final f in frames) f.id: f.name};
      final changes = [
        for (final MapEntry(key: id, value: change) in event.changes.entries)
          l10n.photoChange(change, names[id] ?? ''),
      ].join(', ');
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                const Icon(Icons.history),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.timelineCaption(l10n.date(event.time), changes),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(l10n.timelineHint, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _timeline = null),
                  child: Text(l10n.backToToday),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: WallCanvas(
                frames: wall.frames,
                loadPhoto: wall.load,
                blackAndWhite: _set.blackAndWhite,
                highlighted: event.changes.keys.toSet(),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: WallTimeline(
                events: timeline.events,
                selected: _event,
                onSelected: (i) => setState(() => _event = i),
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        if (_showHint)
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
