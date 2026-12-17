// Every button in the app, one file.
//
// 1. SKELETON  an icon and a label in one line, at least 52 pixels high for gloved fingers
import 'package:flutter/material.dart';

import '../../../theme/recipes.dart';

// 2. VARIANTS  what kind of button it is. The screen chooses one.
enum ButtonVariant {
  plate, //   the yellow one with the hard shadow: one for each screen
  filled, //  a strong choice inside a card or a dialog
  outline, // the other things you can do here
  quiet, //   a small choice in a line of text
}

// 3. STATES  what is happening to it. Every variant has the same three.
enum ButtonState { idle, busy, disabled }

class DynamicButton extends StatelessWidget {
  const DynamicButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = ButtonVariant.plate,
    this.tone = Tone.primary,
    this.icon,
    this.busy = false,
    this.busyLabel,
  });

  final String label;
  final VoidCallback? onPressed; // null means disabled, as everywhere in Flutter
  final ButtonVariant variant;
  final Tone tone; //               danger turns it red; every other tone keeps its colours
  final IconData? icon; //          4. SLOT
  final bool busy;
  final String? busyLabel;

  ButtonState get state => busy ? ButtonState.busy : (onPressed == null ? ButtonState.disabled : ButtonState.idle);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final danger = tone == Tone.danger ? t.danger : null;
    final press = state == ButtonState.idle ? onPressed : null;
    final words = Text(state == ButtonState.busy ? (busyLabel ?? label) : label);
    final mark = switch (state) {
      ButtonState.busy => const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
      _ => icon == null ? null : Icon(icon, size: 20),
    };
    return switch (variant) {
      ButtonVariant.plate => _plate(context, press, words, mark),
      ButtonVariant.filled => FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: danger), onPressed: press, icon: mark, label: words),
      ButtonVariant.outline => OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
              foregroundColor: danger, side: BorderSide(color: danger ?? t.foreground, width: 2)),
          onPressed: press,
          icon: mark,
          label: words),
      ButtonVariant.quiet => TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: danger), onPressed: press, icon: mark, label: words),
    };
  }

  /// Material has no button like this one, so it is drawn by hand: a sticker with a hard shadow.
  Widget _plate(BuildContext context, VoidCallback? press, Widget words, Widget? mark) {
    final t = context.tokens;
    return Semantics(
      button: true,
      enabled: press != null,
      label: label,
      excludeSemantics: true,
      child: Opacity(
        opacity: state == ButtonState.disabled ? .5 : 1,
        child: GestureDetector(
          onTap: press,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: t.plate,
              border: Border.all(color: t.plateInk, width: 2),
              borderRadius: BorderRadius.circular(t.radiusLg),
              boxShadow: [if (state == ButtonState.idle) BoxShadow(color: t.plateInk, offset: const Offset(4, 4))],
            ),
            child: IconTheme(
              data: IconThemeData(color: t.plateInk),
              child: DefaultTextStyle(
                style: context.recipe.body(size: 16, weight: FontWeight.w700, color: t.plateInk),
                child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, spacing: 8,
                    children: [?mark, words]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
