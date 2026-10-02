// Running an action from the contract: "Start diagnosis", "Rider collected", "Tell the rider".
//
// Three kinds of journey, all decided by the contract, none by the screen:
//   * an ordinary command goes into the OUTBOX: it works offline and syncs later;
//   * an action marked `online` (sending an SMS) is never queued: it runs now or not at all;
//   * an action with `confirm` asks first, an action with `input` asks for its fields first.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/recipes.dart';
import '../../concurrency/ids.dart';
import '../../contract/meta.dart';
import '../../net/api_client.dart';
import '../../result.dart';
import '../../session/session.dart';
import '../../state/providers.dart';
import '../feedback.dart';
import '../fields/field_inputs.dart';
import '../fields/form_controller.dart';
import '../format.dart';
import '../primitives/primitives.dart';

/// The commands this person may run on this record right now.
List<ActionMeta> visibleCommands(ModelMeta model, Map<String, Object?> row, SessionState session) {
  final serverSays = (row['_can'] as List?)?.cast<String>().toSet();
  bool allowed(ActionMeta a) => serverSays != null
      ? serverSays.contains(a.name)
      : session is SignedIn && session.can(a.policy);
  return [
    for (final a in model.commands)
      if (allowed(a) && a.allowedIn(row)) a,
  ];
}

Future<void> runAction(BuildContext context, WidgetRef ref, ModelMeta model, Map<String, Object?> row, ActionMeta action) async {
  final rt = ref.read(runtimeProvider);
  final online = rt.network.value;

  if (action.online && !online) {
    showNote(context, '"${action.label}" needs the network. Try again when you are connected.', kind: NoteKind.problem);
    return;
  }
  if (action.confirm != null &&
      !await confirmAction(context, title: action.label, body: action.confirm!, go: action.label, tone: action.tone)) {
    return;
  }
  if (!context.mounted) return;

  var payload = <String, Object?>{};
  if (action.input.isNotEmpty) {
    final asked = await _askInput(context, model, action);
    if (asked == null || !context.mounted) return;
    payload = asked;
  }

  final id = row['id']! as String;
  final version = (row['version'] as num?)?.toInt();

  if (action.online) {
    final result = await rt.api.send(WriteRequest(
        id: newId(), model: model.key, recordId: id, action: action.name, payload: payload, baseVersion: version));
    if (!context.mounted) return;
    switch (result) {
      case Ok(:final value):
        await rt.store.upsertServer(model.key, value);
        if (context.mounted) showNote(context, '${action.label}: done.');
      case Err(:final failure):
        showNote(context, failureText(failure), kind: NoteKind.problem);
    }
    return;
  }

  final queued = await rt.outbox.enqueue(
    model: model.key,
    recordId: id,
    action: action.name,
    changes: payload,
    baseVersion: version,
    optimistic: false, // we cannot guess what a command does; the server's answer will show it
  );
  if (!context.mounted) return;
  switch (queued) {
    case Ok():
      showNote(context, online ? '${action.label}: sent.' : '${action.label}: saved on this phone, will sync.',
          kind: online ? NoteKind.done : NoteKind.savedOffline);
    case Err(:final failure):
      showNote(context, failureText(failure), kind: NoteKind.problem);
  }
}

/// A bottom sheet with the action's input fields ("Paid with: Cash / M-Pesa").
Future<Map<String, Object?>?> _askInput(BuildContext context, ModelMeta model, ActionMeta action) {
  final fields = [
    for (final name in action.input) ?model.field(name),
  ];
  final form = FormController(model, fields: [for (final f in fields) _requiredCopy(f)]);
  return showModalBottomSheet<Map<String, Object?>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(action.label.toUpperCase(), style: context.recipe.figure(26)),
        if (action.confirm != null) ...[
          const SizedBox(height: 6),
          Text(action.confirm!, style: context.recipe.meta),
        ],
        const SizedBox(height: 18),
        for (final f in form.fields) ...[FieldInputs.build(f, form), const SizedBox(height: 16)],
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: PlateButton(
            label: action.label,
            icon: iconFor(action.icon),
            onPressed: () {
              if (form.validate()) Navigator.pop(context, form.changes);
            },
          ),
        ),
      ]),
    ),
    // The sheet is still animating away when the future completes: dispose a moment later.
  ).whenComplete(() {
    unawaited(Future<void>.delayed(const Duration(seconds: 1), form.dispose)); // do not make the caller wait
  });
}

/// An action's input is required even when the model field is optional
/// (paid_via may be empty on a job, but not when the rider collects).
FieldMeta _requiredCopy(FieldMeta f) => FieldMeta({
      'name': f.name,
      'type': f.type,
      'widget': f.widget,
      'label': f.label,
      'required': true,
      'help': f.help,
      'choices': [for (final c in f.choices) {'value': c.value, 'label': c.label, 'tone': c.tone.name}],
    });

/// The row of buttons under a record: the first allowed command is the big yellow one,
/// the rest are quieter. Online-only actions say so on the button.
class ActionBar extends ConsumerWidget {
  const ActionBar({super.key, required this.model, required this.row});

  final ModelMeta model;
  final Map<String, Object?> row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final online = ref.watch(onlineProvider).value ?? true;
    final commands = visibleCommands(model, row, session);
    if (commands.isEmpty) return const SizedBox.shrink();
    // The forward step is the main action; cancelling is never the big button.
    final main = commands.firstWhere((a) => a.tone != Tone.danger && !a.online, orElse: () => commands.first);
    final others = commands.where((a) => a != main).toList();
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PlateButton(label: main.label, icon: iconFor(main.icon), onPressed: () => runAction(context, ref, model, row, main)),
      if (others.isNotEmpty) const SizedBox(height: 12),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final a in others)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: a.tone == Tone.danger ? context.tokens.danger : null,
              side: BorderSide(color: a.tone == Tone.danger ? context.tokens.danger : context.tokens.foreground, width: 2),
            ),
            onPressed: a.online && !online ? null : () => runAction(context, ref, model, row, a),
            icon: Icon(a.online && !online ? Icons.wifi_off_rounded : iconFor(a.icon)),
            label: Text(a.online && !online ? '${a.label} (needs network)' : a.label),
          ),
      ]),
    ]);
  }
}
