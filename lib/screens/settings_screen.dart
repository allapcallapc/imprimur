import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../services/backend_connection.dart';
import '../services/update_service.dart';
import '../widgets/update_dialog.dart';
import 'frame_actions.dart';

/// The app's settings, opened from the home screen's ⚙ button (same layout
/// as Frawly's): which backend the app is connected to, with a way to
/// disconnect (e.g. to switch from staging to production), and the
/// installed version, with a way to check for a newer release.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.updateService});

  /// Lets tests check for updates without reaching GitHub.
  final UpdateService? updateService;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// Made on first use only (most visits never check for updates).
  UpdateService? _ownUpdateService;
  UpdateService get _updateService =>
      widget.updateService ?? (_ownUpdateService ??= UpdateService());
  String? _version;
  bool _checkingForUpdate = false;
  String? _updateStatus;

  /// While the confirm dialog is up or the disconnect runs, so a double tap
  /// doesn't do it twice.
  bool _disconnecting = false;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  @override
  void dispose() {
    // Only the one made here: an injected service belongs to its caller.
    _ownUpdateService?.close();
    super.dispose();
  }

  Future<void> _loadVersion() async {
    String version;
    try {
      version = (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      version = 'unknown';
    }
    if (mounted) setState(() => _version = version);
  }

  Future<void> _checkForUpdates() async {
    setState(() {
      _checkingForUpdate = true;
      _updateStatus = null;
    });
    UpdateInfo? update;
    String? status;
    try {
      update = await _updateService.checkForUpdateOrThrow();
      if (update == null) status = "You're up to date.";
    } on UpdateCheckException catch (e) {
      status = e.message;
    } catch (_) {
      status = "Couldn't check for updates.";
    } finally {
      if (mounted) {
        setState(() {
          _checkingForUpdate = false;
          _updateStatus = status;
        });
      }
    }
    if (update != null && mounted) {
      await showUpdateAvailableDialog(context, _updateService, update);
    }
  }

  Future<void> _disconnect() async {
    setState(() => _disconnecting = true);
    try {
      final confirmed = await confirm(
        context,
        title: 'Disconnect from the backend?',
        message: "You'll need to enter the URL and passphrase again to reconnect.",
        action: 'Disconnect',
      );
      if (!confirmed || !mounted) return;
      final connection = context.read<BackendConnection>();
      final navigator = Navigator.of(context);
      try {
        await connection.disconnect();
      } catch (_) {
        // Still connected: stay here and say so.
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Couldn't disconnect: this device's secure storage failed. Try again."),
            ),
          );
        }
        return;
      }
      // Back to the app's first screen, which is now the connect screen -
      // not left on top of it.
      navigator.popUntil((route) => route.isFirst);
    } finally {
      if (mounted) setState(() => _disconnecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final url = context.watch<BackendConnection>().url;
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
          child: Text(text, style: textTheme.titleMedium),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          heading('Backend'),
          ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: Text(
              url ?? 'Not connected',
              key: const ValueKey('backend-url'),
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: const Text('Frames, sets and photos are stored here.'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: url == null || _disconnecting ? null : _disconnect,
                icon: const Icon(Icons.link_off),
                label: const Text('Disconnect'),
              ),
            ),
          ),
          const Divider(height: 40),
          heading('About'),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(
              _version == null ? 'Version…' : 'Version $_version',
              key: const ValueKey('app-version'),
            ),
          ),
          // Updates are only checked where they can be installed: the
          // sideloaded Android app (the web app is always the latest).
          if (UpdateService.isSupported)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  if (_checkingForUpdate)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else
                    TextButton.icon(
                      onPressed: _checkForUpdates,
                      icon: const Icon(Icons.system_update_outlined),
                      label: const Text('Check for updates'),
                    ),
                  if (_updateStatus != null) ...[
                    const SizedBox(width: 8),
                    Flexible(child: Text(_updateStatus!, style: textTheme.bodySmall)),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
