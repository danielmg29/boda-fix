// The frame around the main screens: the content, the hazard tape when offline, any
// changes that need you, and the navigation bar. The tabs come from the contract and the
// person's role: a mechanic never sees "Invitations".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../kernel/contract/meta.dart';
import '../kernel/session/session.dart';
import '../kernel/state/providers.dart';
import '../kernel/ui/blocks/sync_problems.dart';
import '../kernel/ui/dynamic/dynamic_feedback.dart';
import '../kernel/ui/dynamic/dynamic_navbar.dart';
import '../kernel/ui/format.dart';

/// Today first (when the contract has statistics), then every model the role may list,
/// in the contract's navigation order. Models weighted 90 or more live inside others.
List<Destination> destinationsFor(SessionState session) {
  if (session is! SignedIn) return const [];
  final c = Contract.current;
  return [
    if (c.stats.values.any((s) => session.can('${s.model}.list'))) const Destination('/today', 'Today', Icons.speed_rounded),
    for (final m in c.navigation)
      if (m.navWeight < 90 && session.can('${m.key}.list')) Destination('/m/${m.key}', m.labelPlural, iconFor(m.icon)),
  ].take(5).toList();
}

/// Is the side menu open? Only tablets use it. The person decides, so it is a state.
final menuOpenProvider = NotifierProvider<MenuOpen, bool>(MenuOpen.new);

class MenuOpen extends Notifier<bool> {
  @override
  bool build() => true;
  void toggle() => state = !state;
}

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(onlineProvider).value ?? true;
    final pending = ref.watch(pendingCountProvider).value ?? 0;
    final items = destinationsFor(ref.watch(sessionProvider));
    final index = items.indexWhere((d) => location == d.path || location.startsWith('${d.path}/'));
    final variant = NavVariant.forWidth(MediaQuery.sizeOf(context).width, open: ref.watch(menuOpenProvider));
    final bar = items.length < 2
        ? null // one place needs no menu
        : DynamicNavbar(
            variant: variant,
            items: items,
            selected: index < 0 ? 0 : index,
            onSelect: (i) => context.go(items[i].path),
            onToggle: ref.read(menuOpenProvider.notifier).toggle,
          );

    return Scaffold(
      body: Row(children: [
        if (variant is NavRail) ?bar,
        Expanded(child: child),
      ]),
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          child: online
              ? const SizedBox(width: double.infinity)
              : DynamicFeedback(variant: FeedbackVariant.offline, body: DynamicFeedback.offlineText(pending)),
        ),
        const SyncProblemsStrip(),
        if (variant is NavBottom) ?bar,
      ]),
    );
  }
}
