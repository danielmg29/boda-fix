// Every navigation bar in the app, one file. Read this one slowly: it shows the difference
// between a variant and a state better than any other.
import 'package:flutter/material.dart';

class Destination {
  const Destination(this.path, this.label, this.icon);
  final String path;
  final String label;
  final IconData icon;
}

// 2. VARIANTS  which kind of bar. The width of the screen decides.
// 3. STATES   a rail can be open or closed. A bottom bar cannot, so only NavRail has the field:
//             "a closed bottom bar" cannot even be written down.
sealed class NavVariant {
  const NavVariant();

  /// A phone has its thumbs at the bottom. A tablet on the front desk has room at the side.
  factory NavVariant.forWidth(double width, {required bool open}) =>
      width < 600 ? const NavBottom() : NavRail(open: open);
}

final class NavBottom extends NavVariant {
  const NavBottom();
}

final class NavRail extends NavVariant {
  const NavRail({required this.open});
  final bool open;
}

// 1. SKELETON  a list of places, one of them selected
class DynamicNavbar extends StatelessWidget {
  const DynamicNavbar(
      {super.key, required this.variant, required this.items, required this.selected, required this.onSelect, this.onToggle});

  final NavVariant variant;
  final List<Destination> items;
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) => switch (variant) {
        NavBottom() => NavigationBar(
            selectedIndex: selected,
            onDestinationSelected: onSelect,
            destinations: [for (final d in items) NavigationDestination(icon: Icon(d.icon), label: d.label)],
          ),
        NavRail(:final open) => NavigationRail(
            extended: open,
            selectedIndex: selected,
            onDestinationSelected: onSelect,
            leading: IconButton(
                tooltip: open ? 'Close menu' : 'Open menu',
                icon: Icon(open ? Icons.menu_open_rounded : Icons.menu_rounded),
                onPressed: onToggle),
            destinations: [for (final d in items) NavigationRailDestination(icon: Icon(d.icon), label: Text(d.label))],
          ),
      };
}
