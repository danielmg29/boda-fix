// Every way the app answers a person, one file: in words, with an icon, never colour alone.
import 'package:flutter/material.dart';

import '../../../theme/recipes.dart';
import '../../result.dart';
import '../textures.dart';

// 2. VARIANTS  where the answer appears
enum FeedbackVariant {
  message, // in the middle of an empty or failed page
  offline, // hazard tape above the navigation bar. It means "no network", and nothing else
  pending, // a small line on one record: saved on this phone
  error, //   a red line under a form
}

// 1. SKELETON  an icon or a texture, a sentence, sometimes a button. 4. SLOT  action
class DynamicFeedback extends StatelessWidget {
  const DynamicFeedback({super.key, required this.variant, this.icon, this.title = '', this.body = '', this.action});

  final FeedbackVariant variant;
  final IconData? icon;
  final String title;
  final String body;
  final Widget? action;

  /// The sentence under the hazard tape. [waiting] changes are safe on this phone.
  static String offlineText(int waiting) => waiting == 0
      ? 'No network. You can keep working.'
      : 'No network. $waiting ${waiting == 1 ? 'change' : 'changes'} saved on this phone.';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final r = context.recipe;
    final quiet = r.dark ? t.accent : t.primary;
    return switch (variant) {
      FeedbackVariant.message => ListView(
          physics: const AlwaysScrollableScrollPhysics(), // pull to refresh works on an empty page too
          padding: const EdgeInsets.fromLTRB(32, 72, 32, 32),
          children: [
            Icon(icon, size: 56, color: t.mutedForeground),
            const SizedBox(height: 16),
            Text(title.toUpperCase(), textAlign: TextAlign.center, style: r.figure(24)),
            const SizedBox(height: 8),
            Text(body, textAlign: TextAlign.center, style: r.body(color: t.mutedForeground)),
            if (action != null) Padding(padding: const EdgeInsets.only(top: 12), child: Center(child: action)),
          ],
        ),
      FeedbackVariant.offline => Semantics(
          liveRegion: true,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const HazardTape(),
            Container(
              width: double.infinity,
              color: t.plateInk,
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Row(children: [
                Expanded(child: Text(body, style: r.body(size: 13.5, weight: FontWeight.w600, color: Colors.white))),
                ?action,
              ]),
            ),
          ]),
        ),
      FeedbackVariant.pending => Semantics(
          label: 'Waiting to sync',
          child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
            SizedBox.square(dimension: 10, child: CircularProgressIndicator(strokeWidth: 2, color: quiet)),
            Flexible(child: Text(body.isEmpty ? 'Saved on this phone, will sync' : body,
                style: r.body(size: 12.5, weight: FontWeight.w600, color: quiet))),
          ]),
        ),
      FeedbackVariant.error => Semantics(
          liveRegion: true,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
            Icon(Icons.error_rounded, color: t.danger, size: 20),
            Expanded(child: Text(body, style: r.body(weight: FontWeight.w600, color: t.danger))),
          ]),
        ),
    };
  }
}

/// The fifth place: a note that floats at the bottom and leaves by itself.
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
