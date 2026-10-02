// How the app answers a person: one floating note at a time, in words, with an icon.
import 'package:flutter/material.dart';

import '../../theme/recipes.dart';
import '../result.dart';

enum NoteKind { done, savedOffline, problem }

void showNote(BuildContext context, String text, {NoteKind kind = NoteKind.done, SnackBarAction? action}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final t = context.tokens;
  final (icon, color) = switch (kind) {
    NoteKind.done => (Icons.check_circle_rounded, t.success),
    NoteKind.savedOffline => (Icons.phone_android_rounded, t.plate),
    NoteKind.problem => (Icons.error_rounded, t.danger),
  };
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      action: action,
      duration: Duration(seconds: kind == NoteKind.problem ? 6 : 3),
      content: Row(children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ]),
    ));
}

/// The words for a failure. The server's message when it sent one; ours otherwise.
String failureText(AppFailure f) => switch (f.code) {
      FailureCode.network => 'No network. Try again when you are connected.',
      FailureCode.timeout => 'The server took too long. Try again.',
      FailureCode.forbidden => 'Your role cannot do that.',
      FailureCode.conflict => 'Someone changed this first. Check it and try again.',
      _ => f.message,
    };

/// A plain "are you sure?" with the action's own words. Returns true to go ahead.
Future<bool> confirmAction(BuildContext context, {required String title, required String body, required String go, Tone tone = Tone.primary}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title, style: context.recipe.figure(24)),
      content: Text(body, style: context.recipe.body(size: 16)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: tone == Tone.danger ? context.tokens.danger : null),
          onPressed: () => Navigator.pop(context, true),
          child: Text(go),
        ),
      ],
    ),
  );
  return ok ?? false;
}
