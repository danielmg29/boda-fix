// Everything that opens on top of the screen, one file.
import 'package:flutter/material.dart';

import '../../../theme/recipes.dart';
import 'dynamic_button.dart';

// 2. VARIANTS  a dialog stops you for one answer; a sheet comes up from the bottom, near the thumb
enum OverlayVariant { dialog, sheet }

/// Opens an overlay and waits. Open and closed are its only STATES, and Flutter's Navigator
/// keeps them: the overlay is open until somebody calls Navigator.pop.
Future<T?> showOverlay<T>(
  BuildContext context, {
  required OverlayVariant variant,
  String? title,
  List<Widget> actions = const [],
  required WidgetBuilder body, // SLOT
}) =>
    switch (variant) {
      OverlayVariant.dialog => showDialog<T>(
          context: context,
          builder: (context) => AlertDialog(
            title: title == null ? null : Text(title, style: context.recipe.figure(24)),
            content: body(context),
            actions: actions,
          ),
        ),
      OverlayVariant.sheet => showModalBottomSheet<T>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (context) => Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom), // above the keyboard
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title != null) Text(title.toUpperCase(), style: context.recipe.figure(26)),
              Flexible(child: body(context)),
              ...actions,
            ]),
          ),
        ),
    };

/// A plain "are you sure?" with the action's own words. Returns true to go ahead.
Future<bool> confirmAction(BuildContext context,
    {required String title, required String body, required String go, Tone tone = Tone.primary}) async {
  final ok = await showOverlay<bool>(
    context,
    variant: OverlayVariant.dialog,
    title: title,
    body: (context) => Text(body, style: context.recipe.body(size: 16)),
    actions: [
      DynamicButton(label: 'Not now', variant: ButtonVariant.quiet, onPressed: () => Navigator.pop(context, false)),
      DynamicButton(label: go, variant: ButtonVariant.filled, tone: tone, onPressed: () => Navigator.pop(context, true)),
    ],
  );
  return ok ?? false;
}
