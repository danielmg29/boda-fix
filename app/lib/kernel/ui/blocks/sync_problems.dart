// Changes the server refused or that clashed with someone else's: the only sync state a
// person ever has to act on. Everything else syncs by itself, quietly.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/recipes.dart';
import '../../contract/meta.dart';
import '../../state/providers.dart';
import '../../store/database.dart';
import '../dynamic/dynamic_button.dart';
import '../dynamic/dynamic_feedback.dart';

final syncProblemsProvider =
    StreamProvider<List<OutboxIntent>>((ref) => ref.watch(runtimeProvider).store.watchProblems());

/// A strip above the navigation bar: "2 changes need you". Hidden when there are none.
class SyncProblemsStrip extends ConsumerWidget {
  const SyncProblemsStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final problems = ref.watch(syncProblemsProvider).value ?? const [];
    if (problems.isEmpty) return const SizedBox.shrink();
    final t = context.tokens;
    return Material(
      color: t.danger,
      child: InkWell(
        onTap: () => showModalBottomSheet<void>(
            context: context, showDragHandle: true, isScrollControlled: true, builder: (_) => const _ProblemsSheet()),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            const Icon(Icons.report_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${problems.length} ${problems.length == 1 ? 'change needs' : 'changes need'} you',
                style: context.recipe.body(size: 14, weight: FontWeight.w700, color: Colors.white),
              ),
            ),
            Text('Open', style: context.recipe.body(size: 14, weight: FontWeight.w700, color: Colors.white)),
          ]),
        ),
      ),
    );
  }
}

class _ProblemsSheet extends ConsumerWidget {
  const _ProblemsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final problems = ref.watch(syncProblemsProvider).value ?? const [];
    final rt = ref.watch(runtimeProvider);
    if (problems.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Navigator.maybePop(context);
      });
    }
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        children: [
          Text('CHANGES THAT NEED YOU', style: context.recipe.figure(24)),
          const SizedBox(height: 4),
          Text('These were saved on this phone but the server did not accept them.', style: context.recipe.meta),
          const SizedBox(height: 16),
          for (final p in problems) ...[
            _ProblemCard(
              intent: p,
              onDiscard: () async {
                await rt.outbox.discard(p);
                if (context.mounted) showNote(context, 'Change removed. The server version is back.');
              },
              onRetry: p.state != 'conflict'
                  ? null
                  : () async {
                      final current = await rt.store.readRecord(p.model, p.recordId);
                      await rt.outbox.retryOnTop(p, (current?['version'] as num?)?.toInt() ?? 0);
                    },
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _ProblemCard extends StatelessWidget {
  const _ProblemCard({required this.intent, required this.onDiscard, this.onRetry});

  final OutboxIntent intent;
  final VoidCallback onDiscard;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final model = Contract.current.models[intent.model];
    final action = model?.action(intent.action);
    final payload = (jsonDecode(intent.payload) as Map).cast<String, Object?>();
    final what = [
      for (final e in payload.entries)
        if (e.key != 'id') '${model?.field(e.key)?.label ?? e.key}: ${e.value}',
    ].join(', ');
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(t.radiusBase),
        border: Border.all(color: t.danger, width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${action?.label ?? intent.action} - ${model?.label ?? intent.model}',
            style: context.recipe.body(size: 16, weight: FontWeight.w700)),
        if (what.isNotEmpty) Text(what, style: context.recipe.meta, maxLines: 3, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 8),
        Text(intent.state == 'conflict' ? 'Someone else changed this first.' : (intent.error ?? 'The server refused it.'),
            style: context.recipe.body(size: 14, weight: FontWeight.w600, color: t.danger)),
        const SizedBox(height: 10),
        Wrap(spacing: 10, children: [
          if (onRetry != null) DynamicButton(label: 'Keep mine', variant: ButtonVariant.filled, onPressed: onRetry),
          DynamicButton(
              label: onRetry != null ? 'Use theirs' : 'Remove my change',
              variant: ButtonVariant.outline,
              onPressed: onDiscard),
        ]),
      ]),
    );
  }
}
