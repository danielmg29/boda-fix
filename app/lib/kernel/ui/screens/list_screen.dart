// The derived list screen: any model, from the contract alone.
//
// The bar, the status filter chips, the tickets, the "load more" at the bottom and the
// big yellow "New ..." button are all decided by the model's metadata and the person's role.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/recipes.dart';
import '../../contract/meta.dart';
import '../../session/session.dart';
import '../../state/providers.dart';
import '../../sync/query.dart';
import '../blocks/record_card.dart';
import '../feedback.dart';
import '../format.dart';
import '../primitives/primitives.dart';
import '../slots.dart';

class ListScreen extends ConsumerStatefulWidget {
  const ListScreen({super.key, required this.modelKey, this.initialFilter});

  final String modelKey;
  final String? initialFilter;

  @override
  ConsumerState<ListScreen> createState() => _ListScreenState();
}

class _ListScreenState extends ConsumerState<ListScreen> {
  late String? _filter = widget.initialFilter;
  final _scroll = ScrollController();

  ModelMeta get model => metaOf(widget.modelKey);

  String get _query {
    final badge = Slots.of(model).badge;
    return canonicalQuery({if (badge != null && _filter != null) badge.name: _filter!});
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) {
        ref.read(recordListProvider((model: model.key, query: _query)).notifier).loadMore();
      }
    });
  }

  @override
  void didUpdateWidget(ListScreen old) {
    super.didUpdateWidget(old);
    if (old.initialFilter != widget.initialFilter) _filter = widget.initialFilter;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final args = (model: model.key, query: _query);
    final list = ref.watch(recordListProvider(args));
    final badge = Slots.of(model).badge;
    final canCreate = session is SignedIn &&
        model.action('create') != null &&
        session.can(model.action('create')!.policy);
    final garage = session is SignedIn ? session.member.garage : null;

    return Scaffold(
      body: Column(children: [
        GarageBar(
          title: model.labelPlural,
          subtitle: garage,
          trailing: list.refreshing
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)))
              : null,
          bottom: badge == null || badge.choices.isEmpty ? null : _FilterChips(field: badge, selected: _filter, onSelect: (v) => setState(() => _filter = v)),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: ref.read(recordListProvider(args).notifier).refresh,
            child: switch (list) {
              ListState(status: ListStatus.loading, ids: []) => const _Loading(),
              ListState(status: ListStatus.failed, ids: [], :final failure) =>
                _Message(icon: Icons.cloud_off_rounded, title: 'Could not load ${model.labelPlural.toLowerCase()}', body: failureText(failure!),
                    action: TextButton(onPressed: ref.read(recordListProvider(args).notifier).refresh, child: const Text('Try again'))),
              ListState(ids: []) => _Message(
                  icon: iconFor(model.icon),
                  title: _filter == null ? 'No ${model.labelPlural.toLowerCase()} yet' : 'Nothing here',
                  body: _filter == null
                      ? (canCreate ? 'Tap "${model.action('create')!.label}" to add the first one.' : 'They will appear here.')
                      : 'No ${model.labelPlural.toLowerCase()} are "${badge?.choice(_filter)?.label ?? _filter}" right now.'),
              ListState(:final ids) => ListView.separated(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(14, 16, 14, canCreate ? 110 : 24),
                  itemCount: ids.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, i) => RecordCard(
                    key: ValueKey(ids[i]),
                    model: model,
                    id: ids[i],
                    onTap: () => context.push('/m/${model.key}/${ids[i]}'),
                  ),
                ),
            },
          ),
        ),
      ]),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: canCreate
          ? PlateButton(
              label: model.action('create')!.label,
              icon: Icons.add_rounded,
              onPressed: () => context.push('/m/${model.key}/new'),
            )
          : null,
    );
  }
}

/// "All · Received · Diagnosing · ..." on the tread, scrolling sideways.
class _FilterChips extends StatelessWidget {
  const _FilterChips({required this.field, required this.selected, required this.onSelect});

  final FieldMeta field;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final options = <(String?, String, Tone)>[
      (null, 'All', Tone.neutral),
      for (final c in field.choices) (c.value, c.label, c.tone),
    ];
    return Container(
      color: context.tokens.background,
      height: 56,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final (value, label, tone) = options[i];
          return ChoiceChip(
            label: Text(label),
            selected: selected == value,
            avatar: value == null ? null : Icon(Icons.circle, size: 9, color: context.recipe.tone(tone)),
            onSelected: (_) => onSelect(value),
          );
        },
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(14),
        children: [
          for (var i = 0; i < 4; i++) ...[
            Opacity(opacity: 1 - i * .2, child: const TicketCard(child: SizedBox(height: 88))),
            const SizedBox(height: 12),
          ],
        ],
      );
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.body, this.action});

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(32, 72, 32, 32),
        children: [
          Icon(icon, size: 56, color: context.tokens.mutedForeground),
          const SizedBox(height: 16),
          Text(title.toUpperCase(), textAlign: TextAlign.center, style: context.recipe.figure(24)),
          const SizedBox(height: 8),
          Text(body, textAlign: TextAlign.center, style: context.recipe.body(color: context.tokens.mutedForeground)),
          if (action != null) ...[const SizedBox(height: 12), Center(child: action)],
        ],
      );
}

/// Exposed so other screens (Today) can reuse the empty and error look.
Widget messageView({required IconData icon, required String title, required String body}) =>
    _Message(icon: icon, title: title, body: body);
