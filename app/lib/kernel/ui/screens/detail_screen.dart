// The derived detail screen: one record, every field it has, its blocks and its actions.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/recipes.dart';
import '../../contract/meta.dart';
import '../../state/providers.dart';
import '../actions/actions.dart';
import '../dynamic/dynamic_card.dart';
import '../dynamic/dynamic_feedback.dart';
import '../dynamic/dynamic_value.dart';
import '../overrides.dart';
import '../slots.dart';
import '../textures.dart';

class DetailScreen extends ConsumerWidget {
  const DetailScreen({super.key, required this.modelKey, required this.id});

  final String modelKey;
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = metaOf(modelKey);
    final row = ref.watch(recordProvider((model: modelKey, id: id))).value;
    if (row == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text('This ${model.label.toLowerCase()} is not on this phone.', style: context.recipe.meta)),
      );
    }
    final s = Slots.of(model);
    final canEdit = ((row['_can'] as List?) ?? const []).contains('update');
    final shown = {s.title, s.badge, s.headline, s.code}.nonNulls.map((f) => f.name).toSet();
    final groups = <String, List<FieldMeta>>{};
    for (final f in [...model.fields]..sort((a, b) => a.weight.compareTo(b.weight))) {
      if (f.widget == 'hidden' || f.name == 'version' || shown.contains(f.name)) continue;
      if (row[f.name] == null || '${row[f.name]}'.isEmpty) continue;
      (groups[f.group ?? 'Details'] ??= []).add(f);
    }

    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: _Header(model: model, row: row, slots: s, canEdit: canEdit)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
          sliver: SliverList.list(children: [
            if (row['_pending'] == true) ...[const DynamicFeedback(variant: FeedbackVariant.pending), const SizedBox(height: 14)],
            if (s.headline != null && row[s.headline!.name] != null) ...[
              Text(s.headline!.label.toUpperCase(), style: context.recipe.label.copyWith(letterSpacing: 1.2)),
              const SizedBox(height: 6),
              Text('${row[s.headline!.name]}', style: context.recipe.body(size: 19, weight: FontWeight.w600)),
              const SizedBox(height: 20),
            ],
            for (final g in groups.entries) ...[
              _Section(title: g.key, fields: g.value, row: row),
              const SizedBox(height: 16),
            ],
            for (final block in Overrides.blocksFor(model.key)) ...[
              block(context, model, row),
              const SizedBox(height: 16),
            ],
          ]),
        ),
      ]),
      bottomNavigationBar: visibleCommands(model, row, ref.watch(sessionProvider)).isEmpty
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: context.tokens.card,
                border: Border(top: BorderSide(color: context.tokens.border, width: 1.5)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 12), child: ActionBar(model: model, row: row)),
              ),
            ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.model, required this.row, required this.slots, required this.canEdit});

  final ModelMeta model;
  final Map<String, Object?> row;
  final Slots slots;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final fg = context.recipe.onBar;
    final title = slots.title;
    return Column(children: [
      CheckerPlate(
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 8, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                BackButton(color: fg),
                Expanded(
                  child: slots.code != null && row[slots.code!.name] != null
                      ? Text('No. ${row[slots.code!.name]}', style: context.recipe.figure(17, color: fg.withValues(alpha: .9)))
                      : Text(model.label, style: context.recipe.body(weight: FontWeight.w600, color: fg)),
                ),
                if (canEdit)
                  IconButton(
                    tooltip: 'Edit',
                    color: fg,
                    icon: const Icon(Icons.edit_rounded),
                    onPressed: () => context.push('/m/${model.key}/${row['id']}/edit'),
                  ),
              ]),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(left: 16, right: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: title == null
                          ? const SizedBox.shrink()
                          : title.widget == 'plate'
                              ? DynamicValue(field: title, value: row[title.name], large: true)
                              : Semantics(
                                  header: true,
                                  child: Text('${row[title.name] ?? ''}'.toUpperCase(), style: context.recipe.title.copyWith(fontSize: 34))),
                    ),
                  ),
                  if (slots.badge != null && row[slots.badge!.name] != null)
                    _OnDark(child: DynamicValue(field: slots.badge!, value: row[slots.badge!.name], large: true)),
                ]),
              ),
            ]),
          ),
        ),
      ),
      const TreadBand(),
    ]);
  }
}

/// A stamp on the checker plate needs a light card behind it to stay readable.
class _OnDark extends StatelessWidget {
  const _OnDark({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: context.tokens.card, borderRadius: BorderRadius.circular(8)),
        child: child,
      );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.fields, required this.row});

  final String title;
  final List<FieldMeta> fields;
  final Map<String, Object?> row;

  @override
  Widget build(BuildContext context) {
    final r = context.recipe;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title.toUpperCase(), style: r.figure(18, color: context.tokens.mutedForeground)),
      const SizedBox(height: 8),
      DynamicCard(
        variant: CardVariant.section,
        slots: (
          title: null, badge: null, headline: null, footer: null, trailing: null,
          body: Column(children: [
            for (final (i, f) in fields.indexed) ...[
              if (i > 0) Divider(color: context.tokens.border, height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  SizedBox(width: 110, child: Text(f.label, style: r.label)),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: DynamicValue(field: f, value: row[f.name], large: f.widget == 'image'),
                    ),
                  ),
                ]),
              ),
            ],
          ]),
        ),
      ),
    ]);
  }
}
