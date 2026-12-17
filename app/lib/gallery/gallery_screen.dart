// The gallery: every dynamic component, in every variant and state, on one screen. It is how a
// designer and a developer check the look together, before any real data exists.
import 'package:flutter/material.dart';

import '../kernel/ui/dynamic/dynamic_badge.dart';
import '../kernel/ui/dynamic/dynamic_button.dart';
import '../kernel/ui/dynamic/dynamic_card.dart';
import '../kernel/ui/dynamic/dynamic_feedback.dart';
import '../kernel/ui/primitives/primitives.dart';
import '../theme/recipes.dart';

class GalleryScreen extends StatelessWidget {
  const GalleryScreen({super.key, this.offline = false});

  final bool offline;

  @override
  Widget build(BuildContext context) {
    final r = context.recipe;
    void press() {}
    Widget ticket(String plate, String stamp, Tone tone, String fault, String meta, [Set<CardState> states = const {}]) =>
        DynamicCard(
          states: states,
          onTap: press,
          slots: (
            title: NumberPlate(plate),
            badge: DynamicBadge(variant: BadgeVariant.stamp, label: stamp, tone: tone),
            headline: Text(fault, style: r.body(size: 17, weight: FontWeight.w600)),
            body: null,
            footer: Text(meta, style: r.meta),
            trailing: null,
          ),
        );

    return Scaffold(
      body: Column(children: [
        const GarageBar(subtitle: 'Otieno Motors, Kariobangi', title: 'Job board'),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 120), children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChip(label: const Text('Open 7'), selected: true, onSelected: (_) {}),
              ChoiceChip(label: const Text('Waiting parts 2'), selected: false, onSelected: (_) {}),
              ChoiceChip(label: const Text('Ready 3'), selected: false, onSelected: (_) {}),
            ]),
            _Shelf('DynamicCard: one variant, four states', [
              ticket('KMDK 117C', 'Waiting parts', Tone.warning, 'Chain slipping, sprocket worn',
                  'Achieng Were, waiting 1 h 05 min'),
              ticket('KMFB 482L', 'Diagnosing', Tone.info, 'Front brake not holding',
                  'Juma Kiprono, came in 12 min ago', {CardState.urgent}),
              ticket('KMGA 905Q', 'Fixing', Tone.primary, "Won't start in the morning",
                  'Brian Mutua, came in 40 min ago', {CardState.pending}),
              const DynamicCard(states: {CardState.loading}),
            ]),
            _Shelf('DynamicBadge: every tone', [
              Wrap(spacing: 14, runSpacing: 14, children: [
                for (final tone in Tone.values) DynamicBadge(variant: BadgeVariant.stamp, label: tone.name, tone: tone),
                for (final tone in Tone.values) DynamicBadge(label: tone.name, tone: tone),
                const DynamicBadge(variant: BadgeVariant.tag, label: 'Mechanic'),
              ]),
            ]),
            _Shelf('DynamicButton: four variants, then three states', [
              Wrap(spacing: 12, runSpacing: 14, crossAxisAlignment: WrapCrossAlignment.center, children: [
                for (final v in ButtonVariant.values) DynamicButton(label: v.name, variant: v, onPressed: press),
                DynamicButton(label: 'Cancel job', variant: ButtonVariant.outline, tone: Tone.danger, onPressed: press),
              ]),
              Wrap(spacing: 12, runSpacing: 14, children: [
                DynamicButton(label: 'Save', icon: Icons.save_rounded, onPressed: press),
                DynamicButton(label: 'Save', busy: true, busyLabel: 'Saving...', onPressed: press),
                const DynamicButton(label: 'Save', icon: Icons.save_rounded, onPressed: null),
              ]),
            ]),
            const _Shelf('DynamicFeedback', [
              DynamicFeedback(variant: FeedbackVariant.pending),
              DynamicFeedback(variant: FeedbackVariant.error, body: 'That password is not right.'),
            ]),
            const _Shelf('Signature pieces', [
              Row(children: [NumberPlate('KMFB 482L', size: 30), SizedBox(width: 16), Money('1050.00', size: 30)]),
            ]),
          ]),
        ),
        if (offline) DynamicFeedback(variant: FeedbackVariant.offline, body: DynamicFeedback.offlineText(2)),
      ]),
      floatingActionButton: DynamicButton(label: 'New job', icon: Icons.add, onPressed: press),
    );
  }
}

/// A heading, then samples 12 pixels apart. 28 pixels above, because each shelf is a new subject.
class _Shelf extends StatelessWidget {
  const _Shelf(this.title, this.samples);

  final String title;
  final List<Widget> samples;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12,
            children: [Text(title, style: context.recipe.label), ...samples]),
      );
}
