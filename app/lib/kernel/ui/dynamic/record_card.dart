// Fills the slots of a DynamicCard from any record of any model. The contract, never a
// field's name, decides what goes where.
//
// RecordCard watches ONE record, so a change to one job rebuilds one card, not the list.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/recipes.dart';
import '../../contract/meta.dart';
import '../../state/providers.dart';
import '../slots.dart';
import 'dynamic_card.dart';
import 'dynamic_value.dart';

class RecordCard extends ConsumerWidget {
  const RecordCard({super.key, required this.model, required this.id, this.onTap});

  final ModelMeta model;
  final String id;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final row = ref.watch(recordProvider((model: model.key, id: id))).value;
    if (row == null) return const DynamicCard(states: {CardState.loading});
    return RecordTicket(model: model, row: row, onTap: onTap);
  }
}

/// The same card from a row you already have (search results, tests, the gallery).
class RecordTicket extends StatelessWidget {
  const RecordTicket({super.key, required this.model, required this.row, this.onTap});

  final ModelMeta model;
  final Map<String, Object?> row;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = Slots.of(model);
    final r = context.recipe;
    final urgent = s.urgent(row);
    Widget? view(FieldMeta? f) => f == null || row[f.name] == null ? null : DynamicValue(field: f, value: row[f.name]);
    Text words(String text, {int lines = 1, FontWeight weight = FontWeight.w700, double size = 17}) =>
        Text(text, maxLines: lines, overflow: TextOverflow.ellipsis, style: r.body(size: size, weight: weight));
    final title = s.title;
    final footer = [
      for (final f in [s.subtitle, s.time].nonNulls)
        if (row[f.name] != null) DynamicValue.text(f, row[f.name]),
    ].join('  ·  ');
    final rest = s.rest(model).where((f) => row[f.name] != null).toList();

    return MergeSemantics(
      child: DynamicCard(
        states: {if (urgent) CardState.urgent, if (row['_pending'] == true) CardState.pending},
        onTap: onTap,
        slots: (
          title: title == null
              ? words(model.label)
              : title.widget == 'plate' ? view(title) : words('${row[title.name] ?? ''}'),
          badge: view(s.badge),
          headline: row[s.headline?.name] == null
              ? null
              : words('${row[s.headline!.name]}', lines: 2, weight: FontWeight.w600, size: 16),
          body: rest.isEmpty
              ? null
              : Wrap(spacing: 14, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  for (final f in rest)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('${f.label}  ', style: r.label),
                      DynamicValue(field: f, value: row[f.name]),
                    ]),
                ]),
          footer: Text(footer, style: r.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Row(mainAxisSize: MainAxisSize.min, spacing: 10, children: [
            if (urgent) ?view(s.flag),
            ?view(s.money),
          ]),
        ),
      ),
    );
  }
}
