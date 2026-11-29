import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_bro/app_state.dart';
import 'package:pdf_bro/l10n/app_strings.dart';
import 'package:pdf_bro/main.dart';

void main() {
  testWidgets(
      'PDF Bro onboarding -> home -> files bottom bar -> Indonesian -> tool',
      (tester) async {
    late Directory tempDir;
    late AppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('pdf_bro_test_');
      state = AppState();
      await state.init(tempDir, tempDir);
    });

    addTearDown(() async {
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {}
    });

    await tester.pumpWidget(PdfToolsApp(state: state));
    await tester.pump(const Duration(milliseconds: 400));

    // Onboarding starts on welcome page (no Consent/Privacy Policy gate)
    expect(find.text('Every PDF tool,\none quiet app'), findsOneWidget);

    // Skip onboarding -> goes straight to MainShell
    await tester.tap(find.text('Skip'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(find.text('Tools'), findsOneWidget);
    expect(find.text('Open camera'), findsOneWidget);

    // Switch to Files tab and confirm bottom bar stays anchored at the bottom
    state.setTab(AppTab.files);
    await tester.pumpAndSettle();
    expect(find.text('Files'), findsOneWidget);

    final navBarBox = tester.getRect(find.bySemanticsLabel('Settings'));
    expect(navBarBox.bottom, greaterThan(500));

    // Switch to Settings and verify Privacy Policy & Send feedback are removed and version is 1.0.0
    state.setTab(AppTab.settings);
    await tester.pumpAndSettle();
    expect(find.text('1.0.0'), findsOneWidget);
    expect(find.text('Privacy Policy & Terms'), findsNothing);
    expect(find.text('Send feedback'), findsNothing);

    // Switch to Indonesian language
    await tester.ensureVisible(find.text('Bahasa Indonesia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bahasa Indonesia'));
    await tester.pumpAndSettle();

    expect(find.text('Pengaturan'), findsOneWidget);
    expect(find.text('Versi'), findsOneWidget);

    // Switch back to Tools in Indonesian and open Merge PDFs
    state.setTab(AppTab.tools);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Alat'), findsOneWidget);
    expect(find.text('Gabung PDF'), findsOneWidget);

    await tester.ensureVisible(find.text('Gabung PDF'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gabung PDF'));
    await tester.pumpAndSettle();

    expect(find.text('Pilih PDF'), findsWidgets);
    expect(state.locale.pref, LangPref.id);
  });
}
