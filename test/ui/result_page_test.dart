import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:html2app/src/apk_actions.dart';
import 'package:html2app/src/ui/result_page.dart';

import 'fakes.dart';

void main() {
  Future<void> pumpResult(WidgetTester tester, FakeActions a) =>
      tester.pumpWidget(
        MaterialApp(
          home: ResultPage(
            apk: Uint8List.fromList([1, 2, 3]),
            fileName: 'A.apk',
            actions: a,
          ),
        ),
      );

  testWidgets('hides Install/Share when unsupported', (tester) async {
    await pumpResult(tester, FakeActions(canInstall: false, canShare: false));
    expect(find.text('Install'), findsNothing);
    expect(find.text('Share'), findsNothing);
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('shows Install/Share when supported', (tester) async {
    final a = FakeActions();
    await pumpResult(tester, a);
    expect(find.text('Install'), findsOneWidget);
    await tester.tap(find.text('Share'));
    await tester.pump();
    expect(a.shared, ['A.apk']);
  });

  testWidgets('needsPermission shows SnackBar', (tester) async {
    final a = FakeActions()..installResult = InstallResult.needsPermission;
    await pumpResult(tester, a);
    await tester.tap(find.text('Install'));
    await tester.pump();
    expect(find.textContaining('Allow installs from html2app'), findsOneWidget);
  });

  testWidgets('save cancelled shows no success SnackBar', (tester) async {
    final a = FakeActions()..saveResult = false;
    await pumpResult(tester, a);
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(a.savedNames, ['A.apk']);
    expect(find.text('Saved'), findsNothing);
  });

  testWidgets('save success shows SnackBar', (tester) async {
    await pumpResult(tester, FakeActions());
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Saved'), findsOneWidget);
  });

  testWidgets('IPA result hides Install, shows note, saves as octet-stream',
      (tester) async {
    final a = FakeActions();
    await tester.pumpWidget(
      MaterialApp(
        home: ResultPage(
          apk: Uint8List.fromList([1, 2, 3]),
          fileName: 'A.ipa',
          actions: a,
          isIpa: true,
          note: 'Unsigned: sideload it.',
        ),
      ),
    );
    expect(find.text('Your IPA is ready'), findsOneWidget);
    expect(find.text('Install'), findsNothing);
    expect(find.text('Unsigned: sideload it.'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(a.savedNames, ['A.ipa']);
    expect(a.savedMimes, ['application/octet-stream']);
    expect(find.text('Saved'), findsOneWidget);
  });
}
