// The action bar sits in a Scaffold's bottom bar. It must take only the height it needs:
// a bar that fills the screen hides the whole job (a real bug the screenshots caught).
import 'package:boda_fix/kernel/contract/meta.dart';
import 'package:boda_fix/kernel/session/session.dart';
import 'package:boda_fix/kernel/state/providers.dart';
import 'package:boda_fix/kernel/ui/actions/actions.dart';
import 'package:boda_fix/theme/theme.dart';
import 'package:boda_fix/theme/tokens.g.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Brian extends SessionNotifier {
  @override
  SessionState build() => const SignedIn(
      'brian@bodafix.test', Membership('m1', 'otieno-motors', 'Otieno Motors', 'mechanic', 'Brian Mutua'));
}

void main() {
  testWidgets('the action bar is only as tall as its buttons', (tester) async {
    final row = <String, Object?>{
      'id': 'j1', 'version': 2, 'status': 'waiting_parts', '_can': ['update', 'fix'],
    };
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_Brian.new),
        onlineProvider.overrideWith((ref) => Stream.value(true)),
      ],
      child: MaterialApp(
        theme: buildTheme(AcTokens.light, dark: false),
        home: Scaffold(
          body: const Text('THE JOB'),
          bottomNavigationBar: SafeArea(child: ActionBar(model: metaOf('job'), row: row)),
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('Start fixing'), findsOneWidget);
    expect(tester.getSize(find.byType(ActionBar)).height, lessThan(200));
    expect(find.text('THE JOB'), findsOneWidget);
  });
}
