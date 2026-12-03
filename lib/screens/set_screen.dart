import 'package:flutter/material.dart';

import '../models/frame.dart';
import '../models/frame_set.dart';
import '../services/frame_service.dart';
import '../services/photo_picker.dart';
import '../widgets/name_dialog.dart';
import '../widgets/wall_canvas.dart';
import 'frame_actions.dart';

/// One set, drawn to scale like it hangs on the wall, with each frame's
/// photo. Drag a frame to move it (saved on release), tap it to give it a
/// photo or edit it, + to add a new or existing frame. The menu renames or deletes the set.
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
  String? _error;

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
        _error = e.toString();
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

  Future<void> _openFrame(Frame frame) async {
    if (await showFrameActions(context, _service, widget.photoPicker, _sets, frame)) {
      await _load();
    }
  }

  Future<void> _add() async {
    final unassigned = _unassigned;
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
                title: const Text('New frame'),
                onTap: () => Navigator.pop(context, 'new'),
              ),
              const Divider(),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text('Or add a frame without a set:'),
              ),
              for (final frame in unassigned)
                ListTile(
                  leading: const Icon(Icons.photo_outlined),
                  title: Text(frame.name),
                  subtitle: Text(frame.sizeLabel),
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
      title: 'Rename set',
      confirmLabel: 'Save',
      initialName: _set.name,
    );
    if (name == null || !mounted) return;
    try {
      final renamed = await _service.renameSet(_set.id, name);
      if (!mounted) return;
      setState(() {
        _set = renamed;
        _sets = [for (final s in _sets) s.id == renamed.id ? renamed : s];
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _delete() async {
    final confirmed = await confirm(
      context,
      title: 'Delete "${_set.name}"?',
      message: 'Its frames are kept, without a set.',
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    final deleted = await runWithSnackbar(context, () => _service.deleteSet(_set.id));
    if (deleted && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_set.name),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'rename') _rename();
              if (value == 'delete') _delete();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename set')),
              PopupMenuItem(value: 'delete', child: Text('Delete set')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _loading || _error != null ? null : _add,
        tooltip: 'Add frame',
        child: const Icon(Icons.add),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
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
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    final frames = _inSet;
    if (frames.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No frames in this set yet. Tap + to add one.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            'Drag a frame to place it like on your wall. Tap it to give it a photo or edit it.',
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
            ),
          ),
        ),
      ],
    );
  }
}
