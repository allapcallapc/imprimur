import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../models/frame.dart';
import '../models/frame_set.dart';
import '../services/backend_connection.dart';
import '../services/frame_service.dart';
import '../services/photo_picker.dart';
import '../services/update_service.dart';
import '../widgets/frame_photo.dart';
import '../widgets/name_dialog.dart';
import '../widgets/update_dialog.dart';
import '../widgets/wall_canvas.dart';
import 'frame_actions.dart';
import 'set_screen.dart';
import 'settings_screen.dart';

/// Lists the sets (each with a small to-scale preview of its wall) and the
/// frames that aren't in any set. Tap a set to arrange it, tap a frame to
/// give it a photo or edit it, + to create a set or a frame.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.httpClientOverride,
    this.checkForUpdates = true,
    this.photoPicker = const PhotoPicker(),
  });

  /// Lets tests inject a fake HTTP client into [FrameService].
  final http.Client? httpClientOverride;

  /// Tests turn this off so no real GitHub request is made.
  final bool checkForUpdates;

  /// Picks a frame's photo from the gallery - a fake one in tests.
  final PhotoPicker photoPicker;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final FrameService _service = FrameService(
    connection: context.read<BackendConnection>(),
    httpClient: widget.httpClientOverride,
  );

  List<FrameSet> _sets = const [];
  List<Frame> _frames = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    if (widget.checkForUpdates) {
      // Runs once per launch so a sideloaded install (the app ships as a
      // GitHub Release APK, not through the Play Store) still hears about
      // new releases - see UpdateService.
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkForAppUpdate());
    }
  }

  Future<void> _checkForAppUpdate() async {
    if (!UpdateService.isSupported) return;
    final updateService = UpdateService();
    try {
      final update = await updateService.checkForUpdate();
      if (update == null || !mounted) return;
      await showUpdateAvailableDialog(context, updateService, update);
    } finally {
      updateService.close();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([_service.listSets(), _service.listFrames()]);
      if (!mounted) return;
      setState(() {
        _sets = results[0] as List<FrameSet>;
        _frames = results[1] as List<Frame>;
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

  Future<void> _add() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.dashboard_outlined),
              title: const Text('New set'),
              subtitle: const Text('A group of frames on one wall'),
              onTap: () => Navigator.pop(context, 'set'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_outlined),
              title: const Text('New frame'),
              onTap: () => Navigator.pop(context, 'frame'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'set') {
      await _addSet();
    } else if (choice == 'frame') {
      if (await createFrame(context, _service, _sets)) await _load();
    }
  }

  Future<void> _addSet() async {
    final name = await showNameDialog(context, title: 'New set', confirmLabel: 'Add');
    if (name == null || !mounted) return;
    try {
      final set = await _service.addSet(name);
      if (!mounted) return;
      await _load();
      if (mounted) await _openSet(set);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _openSet(FrameSet set) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => SetScreen(
          service: _service,
          set: set,
          sets: _sets,
          photoPicker: widget.photoPicker,
        ),
      ),
    );
    // Frames may have moved, been added, or the set renamed/deleted.
    if (mounted) await _load();
  }

  Future<void> _openFrame(Frame frame) async {
    if (await showFrameActions(context, _service, widget.photoPicker, _sets, frame)) {
      await _load();
    }
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (context) => const SettingsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Imprimur'),
        actions: [
          IconButton(
            onPressed: _openSettings,
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _loading || _error != null ? null : _add,
        tooltip: 'Add',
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
    if (_sets.isEmpty && _frames.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No sets yet. Tap + to create a set for one of your walls.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final unassigned = [
      for (final f in _frames)
        if (f.setId == null) f,
    ];
    final textTheme = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Text('Sets', style: textTheme.titleMedium),
          ),
          if (_sets.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text('No sets yet. Tap + to create one.'),
            ),
          for (final set in _sets) _buildSetCard(set),
          if (unassigned.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
              child: Text('Frames without a set', style: textTheme.titleMedium),
            ),
            Card(
              child: Column(
                children: [
                  for (final frame in unassigned)
                    ListTile(
                      key: ValueKey('loose-frame-${frame.id}'),
                      leading: frame.hasPhoto
                          ? SizedBox.square(
                              dimension: 40,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: FramePhoto(frame: frame, load: _service.photo),
                              ),
                            )
                          : const Icon(Icons.photo_outlined),
                      title: Text(frame.name),
                      subtitle: Text(frame.sizeLabel),
                      onTap: () => _openFrame(frame),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSetCard(FrameSet set) {
    final frames = [
      for (final f in _frames)
        if (f.setId == set.id) f,
    ];
    final count = frames.length;
    return Card(
      key: ValueKey('set-${set.id}'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openSet(set),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(set.name, style: Theme.of(context).textTheme.titleSmall),
              Text(count == 1 ? '1 frame' : '$count frames'),
              if (frames.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 140,
                  child: IgnorePointer(
                    child: WallCanvas(
                      frames: frames,
                      showLabels: false,
                      loadPhoto: _service.photo,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
