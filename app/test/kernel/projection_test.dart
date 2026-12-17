// The projection rules, checked against the REAL contract: if the backend renames a
// field or changes a role, these tests fail before a mechanic sees a broken card.
import 'package:boda_fix/kernel/contract/meta.dart';
import 'package:boda_fix/kernel/ui/dynamic/record_card.dart';
import 'package:boda_fix/kernel/ui/dynamic/dynamic_input.dart';
import 'package:boda_fix/kernel/ui/fields/form_controller.dart';
import 'package:boda_fix/kernel/ui/slots.dart';
import 'package:boda_fix/kernel/ui/primitives/primitives.dart';
import 'package:boda_fix/theme/theme.dart';
import 'package:boda_fix/theme/tokens.g.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const juma = <String, Object?>{
  'id': '0199a000-0000-7000-8000-000000000001',
  'version': 3,
  'number': 'OTM-0001',
  'plate': 'KMFB 482L',
  'rider_name': 'Juma Kiprono',
  'fault': 'Front brake not holding, noise when braking',
  'priority': 'urgent',
  'status': 'diagnosing',
  'total': '1050.00',
  'mechanic': {'id': 'm1', 'display': 'Brian Mutua'},
  '_can': ['update', 'need_parts', 'fix'],
  '_pending': false,
};

void main() {
  final job = metaOf('job');

  test('slots come from the contract, not from code', () {
    final s = Slots.of(job);
    expect(s.title?.name, 'plate');
    expect(s.badge?.name, 'status');
    expect(s.headline?.name, 'fault');
    expect(s.subtitle?.name, 'rider_name');
    expect(s.money?.name, 'total');
    expect(s.flag?.name, 'priority');
    expect(s.code?.name, 'number');
    expect(s.urgent(juma), isTrue);
    expect(s.urgent({...juma, 'priority': 'routine'}), isFalse);
  });

  test('the plate formatter types like a number plate', () {
    const f = PlateFormatter();
    TextEditingValue type(String s) => f.formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: s));
    expect(type('kmfb482l').text, 'KMFB 482L');
    expect(type('KMF').text, 'KMF');
    expect(type('km-fb 48').text, 'KMFB 48');
    expect(type('kmfb482lzzz').text, 'KMFB 482L');
  });

  test('a form sends only what changed, and relations as plain IDs', () {
    final fields = job.formFields((_) => true);
    final form = FormController(job, initial: juma, fields: fields);
    expect(form.dirty, isFalse);
    form.set('fault', 'Front brake not holding ');
    form.set('mechanic', {'id': 'm2', 'display': 'Kevin Ouma'});
    expect(form.changes, {'fault': 'Front brake not holding', 'mechanic': 'm2'});
    expect(form.shown['mechanic'], {'id': 'm2', 'display': 'Kevin Ouma'});
    form.dispose();
  });

  test('the copy of the server rules catches a bad plate', () {
    final form = FormController(job, fields: job.formFields((_) => true));
    form.set('plate', 'KMFB 48');
    expect(form.validate(), isFalse);
    expect(form.errorsFor('plate'), isNotEmpty);
    form.dispose();
  });

  for (final dark in [false, true]) {
    testWidgets('a job ticket shows plate, stamp, fault and money (${dark ? 'dark' : 'light'})', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(dark ? AcTokens.dark : AcTokens.light, dark: dark),
        home: Scaffold(body: Padding(padding: const EdgeInsets.all(12), child: RecordTicket(model: job, row: juma))),
      ));
      expect(find.byType(NumberPlate), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'Status: Diagnosing')), findsWidgets);
      expect(find.textContaining('Front brake'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'1,050 KES')), findsWidgets);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }
}
