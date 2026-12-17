// A CONFIGURED screen: the derived job detail, plus one block the contract cannot
// describe on its own - the parts used on this job, like the back of a paper job card.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../contract/contract.g.dart';
import '../../kernel/session/session.dart';
import '../../kernel/state/providers.dart';
import '../../kernel/ui/overrides.dart';
import '../../kernel/ui/dynamic/dynamic_button.dart';
import '../../kernel/ui/dynamic/dynamic_card.dart';
import '../../kernel/ui/dynamic/dynamic_feedback.dart';
import '../../kernel/ui/primitives/primitives.dart';
import '../../theme/recipes.dart';

void registerGarage() {
  Overrides.detailBlock('job', (context, model, row) => PartsUsedBlock(job: Job(row)));
}

class PartsUsedBlock extends ConsumerWidget {
  const PartsUsedBlock({super.key, required this.job});

  final Job job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final parts = ref.watch(childrenProvider((model: 'jobpart', field: 'job', parentId: job.id))).value ?? const [];
    final session = ref.watch(sessionProvider);
    final closed = job.status == JobStatus.collected || job.status == JobStatus.cancelled;
    final canAdd = !closed && session is SignedIn && session.can('jobpart.create');
    final r = context.recipe;
    final t = context.tokens;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('PARTS USED', style: r.figure(18, color: t.mutedForeground))),
        if (canAdd)
          DynamicButton(
              label: 'Add part',
              variant: ButtonVariant.quiet,
              icon: Icons.add_rounded,
              onPressed: () => context.push('/m/jobpart/new?job=${job.id}')),
      ]),
      const SizedBox(height: 8),
      DynamicCard(
        variant: CardVariant.section,
        slots: (
          title: null, badge: null, headline: null, footer: null, trailing: null,
          body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (parts.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(canAdd ? 'No parts yet. Tap "Add part" when you fit one.' : 'No parts used.', style: r.meta),
              ),
            for (final p in parts.map(Jobpart.new)) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  Text('${p.quantity ?? 1}×', style: r.figure(18, color: t.mutedForeground)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.part?.display ?? 'Part', style: r.body(size: 15.5, weight: FontWeight.w600)),
                      if (p.pending) const DynamicFeedback(variant: FeedbackVariant.pending),
                    ]),
                  ),
                  if (p.amount != null) Money(p.amount, size: 16, showCurrency: false),
                ]),
              ),
              Divider(color: t.border, height: 1),
            ],
            const SizedBox(height: 10),
            _line(context, 'Labour', job.labour),
            _line(context, 'Parts', job.partsTotal),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: Text('TOTAL', style: r.figure(20))),
              Money(job.total, size: 28),
            ]),
          ]),
        ),
      ),
    ]);
  }

  Widget _line(BuildContext context, String label, String? amount) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(label, style: context.recipe.meta)),
          Money(amount, size: 15, showCurrency: false),
        ]),
      );
}
