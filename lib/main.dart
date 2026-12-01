// Made by devilAPI with <3
// https://github.com/elvisl8/html2app

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'src/apk_actions.dart';
import 'src/key_store.dart';
import 'src/l10n.dart';
import 'src/saved_apps.dart';
import 'src/ui/generator_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(Html2AppApp(prefs: prefs));
}

class Html2AppApp extends StatelessWidget {
  const Html2AppApp({super.key, required this.prefs});

  final SharedPreferences prefs;

  @override
  Widget build(BuildContext context) {
    // L10n wraps MaterialApp, not just home: pushed routes and dialogs
    // are built by the Navigator above home, so wrapping only home would
    // leave every sub-page on the system language.
    return L10n(
      prefs: prefs,
      // The Builder reads the current language below L10n, so MaterialApp
      // gets the matching locale (and RTL layout for Arabic) and rebuilds
      // whenever the language changes.
      child: Builder(
        builder: (context) {
          final language = L10n.of(context).language;
          return MaterialApp(
            title: 'html2app',
            locale: Locale(language.code),
            supportedLocales: [
              for (final l in AppLanguage.values) Locale(l.code),
            ],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: ThemeData(
              useMaterial3: true,
              colorSchemeSeed: const Color(0xFF2196F3),
            ),
            darkTheme: ThemeData(
              useMaterial3: true,
              brightness: Brightness.dark,
              colorSchemeSeed: const Color(0xFF2196F3),
            ),
            themeMode: ThemeMode.dark,
            home: GeneratorPage(
              actions: PlatformApkActions(),
              savedApps: SavedAppsStore(prefs),
              loadKey: () => loadOrCreateSigningKey(prefs),
              replaceKey: (key) => replaceSigningKey(prefs, key),
            ),
          );
        },
      ),
    );
  }
}
