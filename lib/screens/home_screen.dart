import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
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
  /// Why loading failed, said in the current language when shown.
  Object? _error;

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
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _add() async {
    final l10n = context.l10n;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.dashboard_outlined),
              title: Text(l10n.newSet),
              subtitle: Text(l10n.newSetSubtitle),
              onTap: () => Navigator.pop(context, 'set'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_outlined),
              title: Text(l10n.newFrame),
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
    final l10n = context.l10n;
    final name = await showNameDialog(context, title: l10n.newSet, confirmLabel: l10n.add);
    if (name == null || !mounted) return;
    try {
      final set = await _service.addSet(name);
      if (!mounted) return;
      await _load();
      if (mounted) await _openSet(set);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.describeError(e))));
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
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Imprimur'),
        actions: [
          IconButton(
            onPressed: _openSettings,
            tooltip: l10n.settingsTooltip,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _loading || _error != null ? null : _add,
        tooltip: l10n.add,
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
    if (_sets.isEmpty && _frames.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            l10n.homeEmpty,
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
            child: Text(l10n.setsHeading, style: textTheme.titleMedium),
          ),
          if (_sets.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(l10n.noSetsYet),
            ),
          for (final set in _sets) _buildSetCard(set),
          if (unassigned.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
              child: Text(l10n.framesWithoutSet, style: textTheme.titleMedium),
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
                                child: FramePhoto(
                                  frame: frame,
                                  load: _service.photo,
                                  blackAndWhite: frame.showsBlackAndWhite(setDefault: false),
                                ),
                              ),
                            )
                          : const Icon(Icons.photo_outlined),
                      title: Text(frame.name),
                      subtitle: Text(l10n.sizeOf(frame)),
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
              Text(context.l10n.frameCount(count)),
              if (frames.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 140,
                  child: IgnorePointer(
                    child: WallCanvas(
                      frames: frames,
                      showLabels: false,
                      loadPhoto: _service.photo,
                      blackAndWhite: set.blackAndWhite,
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
