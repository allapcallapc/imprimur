import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/frame.dart';
import '../models/photo_history.dart';
import '../services/frame_service.dart';
import '../widgets/frame_photo.dart';
import 'frame_actions.dart';

/// Opens [frame]'s photo history. Returns true if something changed on the
/// backend (a photo put back or deleted), so the caller reloads.
Future<bool> showPhotoHistory(
  BuildContext context,
  FrameService service,
  Frame frame, {
  required bool blackAndWhite,
}) async {
  final changed = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => PhotoHistoryScreen(service: service, frame: frame, blackAndWhite: blackAndWhite),
    ),
  );
  return changed ?? false;
}

/// The photos a frame held before its current one, most recently removed
/// first, each with when it was in the frame: put one back (the current
/// photo moves into the history) or delete it for good.
class PhotoHistoryScreen extends StatefulWidget {
  const PhotoHistoryScreen({
    super.key,
    required this.service,
    required this.frame,
    required this.blackAndWhite,
  });

  final FrameService service;
  final Frame frame;

  /// Whether the frame shows its photos in black and white (its own
  /// setting, else its set's): past photos are drawn the same way.
  final bool blackAndWhite;

  @override
  State<PhotoHistoryScreen> createState() => _PhotoHistoryScreenState();
}

class _PhotoHistoryScreenState extends State<PhotoHistoryScreen> {
  List<PhotoHistoryEntry> _entries = const [];
  bool _loading = true;
  Object? _error;

  /// Whether a photo was put back or deleted - returned when leaving.
  bool _changed = false;

  /// An action in progress: the buttons are off meanwhile.
  bool _busy = false;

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
      final entries = await widget.service.photoHistory(frameId: widget.frame.id);
      if (!mounted) return;
      setState(() {
        _entries = entries;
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

  Future<void> _run(Future<Object?> Function() action, {String? done}) async {
    setState(() => _busy = true);
    final ok = await runWithSnackbar(context, action);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    _changed = true;
    if (done != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    }
    await _load();
  }

  Future<void> _putBack(PhotoHistoryEntry entry) =>
      _run(() => widget.service.putBackPhoto(entry), done: context.l10n.photoPutBack);

  Future<void> _delete(PhotoHistoryEntry entry) async {
    final l10n = context.l10n;
    final confirmed = await confirm(
      context,
      title: l10n.deleteHistoryPhotoTitle,
      message: l10n.deleteHistoryPhotoMessage,
      action: l10n.delete,
    );
    if (!confirmed || !mounted) return;
    await _run(() => widget.service.deleteHistoryPhoto(entry));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.photoHistoryTitle(widget.frame.name))),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    final l10n = context.l10n;
    if (_loading && _entries.isEmpty) {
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
    if (_entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(l10n.photoHistoryEmpty, textAlign: TextAlign.center),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _entries.length,
      separatorBuilder: (_, _) => const Divider(height: 32),
      itemBuilder: (context, i) {
        final entry = _entries[i];
        final frame = entry.inFrame(widget.frame);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              height: 120,
              child: Center(
                child: AspectRatio(
                  aspectRatio: frame.photoAspectRatio,
                  child: FramePhoto(
                    frame: frame,
                    load: (_) => widget.service.historyPhoto(entry),
                    blackAndWhite: widget.blackAndWhite,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.photoHistoryPeriod(l10n.date(entry.assignedAt), l10n.date(entry.removedAt)),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _busy ? null : () => _putBack(entry),
                        icon: const Icon(Icons.restore),
                        label: Text(l10n.putBackPhoto),
                      ),
                      TextButton.icon(
                        onPressed: _busy ? null : () => _delete(entry),
                        icon: const Icon(Icons.delete_outline),
                        label: Text(l10n.delete),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
