import 'package:boda_fix/gallery/gallery_screen.dart';
import 'package:boda_fix/theme/theme.dart';
import 'package:boda_fix/theme/tokens.g.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('the gallery builds in ${dark ? 'dark' : 'light'} mode', (tester) async {
      final semantics = tester.ensureSemantics(); // semantics labels are what TalkBack reads
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(dark ? AcTokens.dark : AcTokens.light, dark: dark),
        home: const GalleryScreen(offline: true),
      ));
      expect(find.text('JOB BOARD'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'Status: Diagnosing')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('Number plate K M F B')), findsWidgets);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }
}
