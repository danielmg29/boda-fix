// Every card in the app, one file: a page torn from the duplicate job book.
//
//   [ KMFA 123B ]                 (DIAGNOSING)     title · badge
//   Brakes squeal, front disc worn                 headline
//   Juma Otieno  ·  12 min ago          KES 1,050  footer · trailing
import 'package:flutter/material.dart';

import '../../../theme/recipes.dart';
import '../textures.dart';
import 'dynamic_feedback.dart';

// 2. VARIANTS  what kind of card it is: how the slots are arranged, and the room around them
enum CardVariant {
  record, //  one job, one part, one member, in a list
  stat, //    one big number on the Today board
  section, // a group of lines on a detail page
}

// 3. STATES  what is happening to it. Written once, for every variant. A job can be urgent
// AND waiting to sync, so a card holds a set of states, as Flutter's own widgets do.
enum CardState {
  loading, // grey bars where the words will be
  urgent, //  a red bar inside the edge
  pending, // saved on this phone, not yet on the server
}

/// 4. SLOTS  the same names as the Figma component in Book 3. All are optional.
typedef CardSlots = ({Widget? title, Widget? badge, Widget? headline, Widget? body, Widget? footer, Widget? trailing});

const CardSlots noSlots = (title: null, badge: null, headline: null, body: null, footer: null, trailing: null);

class DynamicCard extends StatelessWidget {
  const DynamicCard({
    super.key,
    this.variant = CardVariant.record,
    this.states = const {},
    this.slots = noSlots,
    this.onTap,
  });

  final CardVariant variant;
  final Set<CardState> states;
  final CardSlots slots;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final loading = states.contains(CardState.loading);
    // 1. SKELETON  perforated left edge, square-ish left corners, round right corners
    final shape = BorderRadius.horizontal(
        left: Radius.circular(t.radiusTicketNotch), right: Radius.circular(t.radiusLg));
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(color: t.border, offset: const Offset(0, 1.5)),
          BoxShadow(
              color: Colors.black.withValues(alpha: context.recipe.dark ? .35 : .12),
              blurRadius: 16, offset: const Offset(0, 8), spreadRadius: -10),
        ],
      ),
      child: Material(
        color: t.card,
        borderRadius: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: loading ? null : onTap,
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(width: 6),
              Perforation(hole: t.background),
              Container(width: 4, color: states.contains(CardState.urgent) ? t.danger : null),
              Expanded(
                child: Padding(
                  padding: switch (variant) {
                    CardVariant.record => const EdgeInsets.fromLTRB(12, 14, 16, 14),
                    CardVariant.stat => const EdgeInsets.fromLTRB(12, 14, 14, 14),
                    CardVariant.section => const EdgeInsets.fromLTRB(12, 6, 16, 6),
                  },
                  child: loading ? const _Bones() : _arrange(states.contains(CardState.pending)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _arrange(bool waiting) {
    final s = slots;
    return switch (variant) {
      CardVariant.record => Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
          if (s.title != null || s.badge != null)
            Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
              Expanded(child: Align(alignment: Alignment.centerLeft, child: s.title)),
              ?s.badge,
            ]),
          ?s.headline,
          ?s.body,
          if (waiting || s.footer != null || s.trailing != null)
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: waiting
                    ? const DynamicFeedback(variant: FeedbackVariant.pending)
                    : (s.footer ?? const SizedBox.shrink()),
              ),
              ?s.trailing,
            ]),
        ]),
      CardVariant.stat => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ?s.badge,
          const Spacer(),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: s.title),
          const SizedBox(height: 6),
          Row(children: [Expanded(child: s.footer ?? const SizedBox.shrink()), ?s.trailing]),
        ]),
      CardVariant.section => s.body ?? const SizedBox.shrink(),
    };
  }
}

class _Bones extends StatelessWidget {
  const _Bones();

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 11, children: [
        for (final (w, h) in const [(120.0, 26.0), (220.0, 14.0), (160.0, 12.0)])
          Container(
              width: w, height: h,
              decoration: BoxDecoration(color: context.tokens.muted, borderRadius: BorderRadius.circular(4))),
      ]);
}
