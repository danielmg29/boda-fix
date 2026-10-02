// "Today at the garage": the contract's statistics as a board of big painted numbers.
// Online only, because the numbers are about now. Offline it says so instead of lying.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/recipes.dart';
import '../../contract/meta.dart';
import '../../result.dart';
import '../../session/session.dart';
import '../../state/providers.dart';
import '../feedback.dart';
import '../primitives/primitives.dart';
import '../slots.dart';
import 'list_screen.dart';

class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final stats = ref.watch(statsProvider);
    final who = session is SignedIn ? session : null;
    final hello = who == null ? 'Habari' : 'Habari, ${who.member.displayName.split(' ').first}';

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(statsProvider.future),
        child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
          SliverToBoxAdapter(
            child: GarageBar(
              title: 'Today',
              subtitle: who == null ? hello : '$hello  ·  ${who.member.garage}',
              trailing: who == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _RoleTag(who.role?.label ?? who.member.role)),
            ),
          ),
          ...switch (stats) {
            AsyncData(value: Ok(:final value)) => [
                for (final stat in Contract.current.stats.values)
                  if (value[stat.name] is Map) ..._board(context, stat, (value[stat.name]! as Map).cast<String, Object?>()),
              ],
            AsyncData(value: Err(:final failure)) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: messageView(
                    icon: failure.code == FailureCode.network ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
                    title: failure.code == FailureCode.network ? 'Numbers need the network' : 'Could not load today',
                    body: failure.code == FailureCode.network
                        ? 'Your jobs are still on this phone. Open Jobs to keep working.'
                        : failureText(failure),
                  ),
                ),
              ],
            _ => [const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))],
          },
        ]),
      ),
    );
  }

  List<Widget> _board(BuildContext context, StatMeta stat, Map<String, Object?> values) {
    final model = Contract.current.models[stat.model];
    final badge = model == null ? null : Slots.of(model).badge;
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 10),
        sliver: SliverToBoxAdapter(
          child: Text(stat.label.toUpperCase(), style: context.recipe.figure(20, color: context.tokens.mutedForeground)),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        sliver: SliverGrid.count(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.08,
          children: [
            for (final item in stat.items)
              _StatTile(
                item: item,
                value: '${values[item.key] ?? '0'}',
                // A number named after a status opens the list filtered to that status.
                onTap: badge?.choice(item.key) == null ? null : () => context.go('/m/${stat.model}?${badge!.name}=${item.key}'),
              ),
          ],
        ),
      ),
    ];
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.item, required this.value, this.onTap});

  final StatItem item;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final r = context.recipe;
    final color = r.tone(item.tone);
    final money = item.format == 'currency';
    return Semantics(
      button: onTap != null,
      label: '${item.label}: ${money ? '${item.currency ?? 'KES'} ${formatMoney(value)}' : value}',
      excludeSemantics: true,
      child: TicketCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(12, 14, 14, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 28, height: 5, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: money
                ? Money(value, currency: item.currency ?? 'KES', size: 40)
                : Text(value, style: r.figure(64, color: item.tone == Tone.primary ? null : color)),
          ),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: Text(item.label, style: r.body(size: 14, weight: FontWeight.w600), maxLines: 2)),
            if (onTap != null) Icon(Icons.arrow_forward_rounded, size: 18, color: context.tokens.mutedForeground),
          ]),
        ]),
      ),
    );
  }
}

/// The person's role, as a small yellow plate on the bar.
class _RoleTag extends StatelessWidget {
  const _RoleTag(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 5, 10, 4),
      decoration: BoxDecoration(
        color: t.plate,
        border: Border.all(color: t.plateInk, width: 1.5),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label.toUpperCase(), style: context.recipe.figure(14, color: t.plateInk)),
    );
  }
}
