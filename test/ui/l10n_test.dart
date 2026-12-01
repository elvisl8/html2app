@TestOn('vm')
library;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:html2app/src/apk/signing_key.dart';
import 'package:html2app/src/l10n.dart';
import 'package:html2app/src/saved_apps.dart';
import 'package:html2app/src/ui/generator_page.dart';

import 'fakes.dart';

void main() {
  late SigningKey key;
  setUpAll(() => key = SigningKey.generate());

  Future<(SharedPreferences, SavedAppsStore)> pumpPage(
    WidgetTester tester, {
    String? language,
  }) async {
    SharedPreferences.setMockInitialValues(
      language == null ? {} : {languagePrefKey: language},
    );
    final prefs = await SharedPreferences.getInstance();
    final store = SavedAppsStore(prefs);
    // Mirrors main.dart: L10n wraps MaterialApp so pushed routes and
    // dialogs see the chosen language too, and a Builder below L10n hands
    // MaterialApp the matching locale.
    await tester.pumpWidget(
      L10n(
        prefs: prefs,
        child: Builder(
          builder: (context) {
            final current = L10n.of(context).language;
            return MaterialApp(
              locale: Locale(current.code),
              supportedLocales: [
                for (final l in AppLanguage.values) Locale(l.code),
              ],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: GeneratorPage(
                actions: FakeActions(),
                savedApps: store,
                loadKey: () async => key,
                replaceKey: (_) async {},
              ),
            );
          },
        ),
      ),
    );
    return (prefs, store);
  }

  // The Generate button sits at the bottom of a scrolling form; the sliver
  // only builds it once it is scrolled into view. Drag the form's ListView
  // until the button exists (scrollUntilVisible cannot target it: the page
  // has two Scrollables, and a ListView is not itself a Scrollable).
  Future<void> scrollToGenerate(WidgetTester tester) async {
    for (
      var i = 0;
      i < 10 && find.byKey(const Key('generate')).evaluate().isEmpty;
      i++
    ) {
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pump();
    }
  }

  test('there are 15 supported languages', () {
    expect(AppLanguage.values.length, 15);
    expect(AppLanguage.values.map((l) => l.code).toSet().length, 15);
    expect(AppLanguage.values.map((l) => l.nativeName).toSet().length, 15);
  });

  test('fromCode round-trips all 15 language codes', () {
    for (final language in AppLanguage.values) {
      expect(AppLanguage.fromCode(language.code), language);
      // The stored preference is the enum name, which equals its code.
      expect(AppLanguage.fromCode(language.name), language);
    }
    expect(AppLanguage.fromCode(null), AppLanguage.en);
    expect(AppLanguage.fromCode(''), AppLanguage.en);
    expect(AppLanguage.fromCode('xx'), AppLanguage.en);
    expect(AppLanguage.fromCode('EN'), AppLanguage.en);
  });

  test('fromLocale maps system locales, unknown falls back to English', () {
    for (final language in AppLanguage.values) {
      expect(AppLanguage.fromLocale(Locale(language.code)), language);
    }
    expect(AppLanguage.fromLocale(const Locale('xx')), AppLanguage.en);
    expect(AppLanguage.fromLocale(const Locale('zh', 'TW')), AppLanguage.zh);
    expect(AppLanguage.fromLocale(const Locale('pt', 'BR')), AppLanguage.pt);
  });

  test('every language covers the English key set', () {
    // NOTE: fails until the per-language translations land — the 13 new
    // languages have no entries yet, so their key sets are empty and the
    // UI falls back to English for them.
    final englishKeys = AppStrings.keysFor(AppLanguage.en);
    expect(englishKeys, isNotEmpty);
    for (final language in AppLanguage.values) {
      expect(
        AppStrings.keysFor(language),
        englishKeys,
        reason: '${language.code} is missing keys',
      );
    }
  });

  testWidgets('Chinese preference renders Chinese UI', (tester) async {
    await pumpPage(tester, language: 'zh');
    // The preview reuses the app-name label as its title while the field
    // is empty, so type a name first to leave exactly one '应用名称'.
    await tester.enterText(find.byKey(const Key('name-field')), '测试应用');
    await tester.pump();
    // Check the top of the form before scrolling: the sliver unmounts it
    // once the Generate button is scrolled into view.
    expect(find.text('应用名称'), findsOneWidget);
    expect(find.text('网址'), findsOneWidget);
    expect(find.byTooltip('我的应用'), findsOneWidget);
    // The language button shows the current language's native name.
    expect(find.text('中文'), findsOneWidget);
    await scrollToGenerate(tester);
    expect(find.text('生成 APK'), findsOneWidget);
    expect(find.text('Generate'), findsNothing);
  });

  testWidgets('English preference renders English UI', (tester) async {
    await pumpPage(tester, language: 'en');
    // The preview reuses the app-name label as its title while the field
    // is empty, so type a name first to leave exactly one 'App name'.
    await tester.enterText(find.byKey(const Key('name-field')), 'Test App');
    await tester.pump();
    // Check the top of the form before scrolling: the sliver unmounts it
    // once the Generate button is scrolled into view.
    expect(find.text('App name'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('生成'), findsNothing);
    await scrollToGenerate(tester);
    expect(find.text('Generate APK'), findsOneWidget);
  });

  testWidgets('language menu lists all 15 languages, current one checked', (
    tester,
  ) async {
    await pumpPage(tester, language: 'zh');
    await tester.tap(find.text('中文'));
    await tester.pumpAndSettle();
    expect(find.byType(CheckedPopupMenuItem<AppLanguage>), findsNWidgets(15));
    for (final language in AppLanguage.values) {
      expect(find.text(language.nativeName), findsWidgets);
    }
    final items = tester.widgetList<CheckedPopupMenuItem<AppLanguage>>(
      find.byType(CheckedPopupMenuItem<AppLanguage>),
    );
    expect(items.where((item) => item.checked).length, 1);
    expect(items.where((item) => item.checked).single.value, AppLanguage.zh);
  });

  testWidgets('language menu switches and persists the choice', (tester) async {
    final (prefs, _) = await pumpPage(tester, language: 'zh');
    await tester.tap(find.text('中文'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(CheckedPopupMenuItem<AppLanguage>, 'English'),
    );
    await tester.pumpAndSettle();
    await scrollToGenerate(tester);
    expect(find.text('Generate APK'), findsOneWidget);
    expect(prefs.getString(languagePrefKey), 'en');

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(CheckedPopupMenuItem<AppLanguage>, '中文'),
    );
    await tester.pumpAndSettle();
    await scrollToGenerate(tester);
    expect(find.text('生成 APK'), findsOneWidget);
    expect(prefs.getString(languagePrefKey), 'zh');
  });

  testWidgets('setLanguage switches and persists the choice', (tester) async {
    final (prefs, _) = await pumpPage(tester, language: 'zh');
    final context = tester.element(find.byType(GeneratorPage));
    await L10n.setLanguage(context, AppLanguage.es);
    await tester.pumpAndSettle();
    expect(prefs.getString(languagePrefKey), 'es');
    // Spanish is translated, so the Generate button shows the Spanish
    // text while the language button shows the native name.
    expect(find.text('Español'), findsOneWidget);
    await scrollToGenerate(tester);
    expect(find.text('Generar APK'), findsOneWidget);
  });

  testWidgets('Arabic uses RTL layout, English uses LTR', (tester) async {
    final (prefs, _) = await pumpPage(tester, language: 'en');
    final context = tester.element(find.byType(GeneratorPage));
    expect(Directionality.of(context), TextDirection.ltr);
    await L10n.setLanguage(context, AppLanguage.ar);
    await tester.pumpAndSettle();
    expect(prefs.getString(languagePrefKey), 'ar');
    final arContext = tester.element(find.byType(GeneratorPage));
    expect(Directionality.of(arContext), TextDirection.rtl);
  });

  testWidgets('advanced settings follow the chosen language',
      (tester) async {
    await pumpPage(tester, language: 'zh');
    await tester.tap(find.byKey(const Key('advanced-settings')));
    await tester.pumpAndSettle();
    expect(find.text('屏幕方向'), findsOneWidget);
    expect(find.text('显示'), findsOneWidget);
    expect(find.text('Screen orientation'), findsNothing);
  });

  testWidgets('without a provider the UI falls back to the system locale',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      MaterialApp(
        home: GeneratorPage(
          actions: FakeActions(),
          savedApps: SavedAppsStore(prefs),
          loadKey: () async => key,
          replaceKey: (_) async {},
        ),
      ),
    );
    // The test environment reports an English locale.
    await scrollToGenerate(tester);
    expect(find.text('Generate APK'), findsOneWidget);
  });
}
