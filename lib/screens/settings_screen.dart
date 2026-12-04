import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../services/backend_connection.dart';
import '../services/language_setting.dart';
import '../services/update_service.dart';
import '../widgets/update_dialog.dart';
import 'frame_actions.dart';

/// The app's settings, opened from the home screen's ⚙ button (same layout
/// as Frawly's): which backend the app is connected to, with a way to
/// disconnect (e.g. to switch from staging to production), the app's
/// language (the device's by default), and the installed version, with a
/// way to check for a newer release.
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
  /// Null while it's read; '' if it can't be.
  String? _version;
  bool _checkingForUpdate = false;

  /// The last update check's result, said in the current language (which
  /// can change while it's shown).
  String Function(AppLocalizations l10n)? _updateStatus;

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
      version = '';
    }
    if (mounted) setState(() => _version = version);
  }

  Future<void> _checkForUpdates() async {
    // A second tap before the spinner shows.
    if (_checkingForUpdate) return;
    setState(() {
      _checkingForUpdate = true;
      _updateStatus = null;
    });
    UpdateInfo? update;
    String Function(AppLocalizations l10n)? status;
    try {
      update = await _updateService.checkForUpdateOrThrow();
      if (update == null) status = (l10n) => l10n.upToDate;
    } on UpdateCheckException catch (e) {
      status = (l10n) => l10n.describeError(e);
    } catch (_) {
      status = (l10n) => l10n.updateCheckFailed;
    } finally {
      if (mounted) {
        setState(() {
          _checkingForUpdate = false;
          _updateStatus = status;
        });
      }
    }
    if (update != null && mounted) {
      final shown = await showUpdateAvailableDialog(context, _updateService, update);
      // Another one is already being offered or downloaded.
      if (!shown && mounted) setState(() => _updateStatus = (l10n) => l10n.updateAlreadyInProgress);
    }
  }

  Future<void> _disconnect() async {
    setState(() => _disconnecting = true);
    try {
      final l10n = context.l10n;
      final confirmed = await confirm(
        context,
        title: l10n.disconnectTitle,
        message: l10n.disconnectMessage,
        action: l10n.disconnect,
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
            SnackBar(content: Text(context.l10n.disconnectFailed)),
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

  Future<void> _chooseLanguage(Locale? locale) async {
    try {
      await context.read<LanguageSetting>().choose(locale);
    } catch (_) {
      // Already switched; it just won't be remembered.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.languageSaveFailed)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final url = context.watch<BackendConnection>().url;
    final language = context.watch<LanguageSetting>().locale;
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
          child: Text(text, style: textTheme.titleMedium),
        );
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        children: [
          heading(l10n.backendHeading),
          ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: Text(
              url ?? l10n.notConnected,
              key: const ValueKey('backend-url'),
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(l10n.backendSubtitle),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: url == null || _disconnecting ? null : _disconnect,
                icon: const Icon(Icons.link_off),
                label: Text(l10n.disconnect),
              ),
            ),
          ),
          const Divider(height: 40),
          heading(l10n.languageHeading),
          ListTile(
            leading: const Icon(Icons.translate),
            title: DropdownButtonHideUnderline(
              child: DropdownButton<Locale?>(
                key: const ValueKey('language'),
                value: language,
                isExpanded: true,
                items: [
                  DropdownMenuItem(value: null, child: Text(l10n.languageDevice)),
                  for (final locale in LanguageSetting.choices)
                    DropdownMenuItem(value: locale, child: Text(_languageName(l10n, locale))),
                ],
                onChanged: _chooseLanguage,
              ),
            ),
          ),
          const Divider(height: 40),
          heading(l10n.aboutHeading),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(
              switch (_version) {
                null => l10n.versionLoading,
                '' => l10n.version(l10n.versionUnknown),
                final version => l10n.version(version),
              },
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
                      label: Text(l10n.checkForUpdates),
                    ),
                  if (_updateStatus != null) ...[
                    const SizedBox(width: 8),
                    Flexible(child: Text(_updateStatus!(l10n), style: textTheme.bodySmall)),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Each language by its own name, as language pickers do - so it can be
/// found whatever language the app is in.
String _languageName(AppLocalizations l10n, Locale locale) => switch (locale.languageCode) {
      'fr' => l10n.languageNameFr,
      _ => l10n.languageNameEn,
    };
