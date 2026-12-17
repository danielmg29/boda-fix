// Every small word with a colour, one file. Always a word, never colour alone.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme/recipes.dart';

// 2. VARIANTS  what kind of word it is
enum BadgeVariant {
  stamp, // the status of a record, like a rubber stamp in the job book
  pill, //  any other choice: "Urgent", "M-Pesa"
  tag, //   who you are: the yellow plate with your role
}

// 1. SKELETON  a border around one word. A badge has no states: it only reports one.
class DynamicBadge extends StatelessWidget {
  const DynamicBadge({super.key, required this.label, this.variant = BadgeVariant.pill, this.tone = Tone.neutral, this.size = 13});

  final String label;
  final BadgeVariant variant;
  final Tone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final r = context.recipe;
    final color = r.tone(tone);
    return switch (variant) {
      BadgeVariant.stamp => Semantics(
          label: 'Status: $label',
          excludeSemantics: true,
          child: Transform.rotate(
            angle: -4 * math.pi / 180,
            child: Container(
              padding: EdgeInsets.fromLTRB(size * .6, size * .45, size * .6, size * .35),
              decoration: BoxDecoration(
                  border: Border.all(color: color, width: 2), borderRadius: BorderRadius.circular(4)),
              child: Text(label.toUpperCase(), style: r.figure(size, color: color).copyWith(letterSpacing: size * 0.1)),
            ),
          ),
        ),
      BadgeVariant.pill => Container(
          padding: const EdgeInsets.fromLTRB(9, 4, 10, 4),
          decoration: BoxDecoration(
              color: color.withValues(alpha: r.dark ? .22 : .12),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: color.withValues(alpha: .45))),
          child: Text(label, style: r.body(size: 12.5, weight: FontWeight.w700, color: color)),
        ),
      BadgeVariant.tag => Container(
          padding: const EdgeInsets.fromLTRB(10, 5, 10, 4),
          decoration: BoxDecoration(
              color: t.plate, border: Border.all(color: t.plateInk, width: 1.5), borderRadius: BorderRadius.circular(6)),
          child: Text(label.toUpperCase(), style: r.figure(14, color: t.plateInk)),
        ),
    };
  }
}
