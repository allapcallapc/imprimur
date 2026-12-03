import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'l10n/app_localizations.dart';
import 'screens/connect_screen.dart';
import 'screens/home_screen.dart';
import 'services/backend_connection.dart';
import 'services/language_setting.dart';
import 'theme/app_colors.dart';

void main() {
  runApp(const ImprimurApp());
}

class ImprimurApp extends StatelessWidget {
  const ImprimurApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => BackendConnection()..loadStored()),
        ChangeNotifierProvider(create: (_) => LanguageSetting()..load()),
      ],
      child: Consumer<LanguageSetting>(
        builder: (context, language, _) => MaterialApp(
          title: 'Imprimur',
          debugShowCheckedModeBanner: false,
          // Light only: the logo's palette on an off-white page.
          theme: AppColors.theme,
          themeMode: ThemeMode.light,
          // English or French. With no language chosen in settings (null),
          // the device's: a French phone (fr-FR, fr-CA...) gets French, any
          // other language English (the first supported locale).
          locale: language.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          // The app's strings plus Flutter's own (date pickers, "Back"...).
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const _Root(),
        ),
      ),
    );
  }
}

/// Gates between [ConnectScreen] and [HomeScreen] on [BackendConnection]'s
/// state - a spinner only for the brief secure-storage reads (the
/// connection and the language) on launch. Disconnecting rebuilds this
/// back to [ConnectScreen].
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final connection = context.watch<BackendConnection>();
    // Both are quick reads from this device's secure storage.
    if (connection.isLoading || context.watch<LanguageSetting>().isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return connection.isConnected ? const HomeScreen() : const ConnectScreen();
  }
}
