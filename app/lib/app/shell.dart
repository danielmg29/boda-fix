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
import '../kernel/ui/format.dart';
import '../kernel/ui/primitives/primitives.dart';

class Destination {
  const Destination(this.path, this.label, this.icon);
  final String path;
  final String label;
  final IconData icon;
}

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

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final online = ref.watch(onlineProvider).value ?? true;
    final pending = ref.watch(pendingCountProvider).value ?? 0;
    final destinations = destinationsFor(session);
    final path = location;
    final index = destinations.indexWhere((d) => path == d.path || path.startsWith('${d.path}/'));

    return Scaffold(
      body: child,
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          child: online ? const SizedBox(width: double.infinity) : OfflineBanner(pending: pending),
        ),
        const SyncProblemsStrip(),
        if (destinations.length >= 2)
          NavigationBar(
            selectedIndex: index < 0 ? 0 : index,
            onDestinationSelected: (i) => context.go(destinations[i].path),
            destinations: [
              for (final d in destinations) NavigationDestination(icon: Icon(d.icon), label: d.label),
            ],
          ),
      ]),
    );
  }
}
