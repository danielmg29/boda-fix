// The projected card: any record, drawn as a job ticket from its slots.
//
//   [ KMFA 123B ]                 (DIAGNOSING)
//   Brakes squeal, front disc worn
//   Juma Otieno  ·  12 min ago          KES 1,050
//
// It watches ONE record, so a change to one job rebuilds one card, not the list.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/recipes.dart';
import '../../contract/meta.dart';
import '../../state/providers.dart';
import '../fields/field_views.dart';
import '../primitives/primitives.dart';
import '../slots.dart';

class RecordCard extends ConsumerWidget {
  const RecordCard({super.key, required this.model, required this.id, this.onTap});

  final ModelMeta model;
  final String id;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final row = ref.watch(recordProvider((model: model.key, id: id))).value;
    if (row == null) return const _CardSkeleton();
    return RecordTicket(model: model, row: row, onTap: onTap);
  }
}

/// The same ticket from a row you already have (search results, tests, the gallery).
class RecordTicket extends StatelessWidget {
  const RecordTicket({super.key, required this.model, required this.row, this.onTap});

  final ModelMeta model;
  final Map<String, Object?> row;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = Slots.of(model);
    final r = context.recipe;
    Widget? view(FieldMeta? f, {bool large = false}) =>
        f == null || row[f.name] == null ? null : FieldViews.build(context, f, row[f.name], large: large);
    final title = s.title;
    final titleWidget = title == null
        ? Text(model.label, style: r.body(size: 17, weight: FontWeight.w700))
        : title.widget == 'plate'
            ? FieldViews.build(context, title, row[title.name])
            : Text('${row[title.name] ?? ''}',
                style: r.body(size: 17, weight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis);
    final metaLine = [
      if (s.subtitle != null && row[s.subtitle!.name] != null) FieldViews.text(s.subtitle!, row[s.subtitle!.name]),
      if (s.time != null && row[s.time!.name] != null) FieldViews.text(s.time!, row[s.time!.name]),
    ].join('  ·  ');
    final rest = s.rest(model).where((f) => row[f.name] != null).toList();
    final pending = row['_pending'] == true;

    return MergeSemantics(
      child: TicketCard(
        urgent: s.urgent(row),
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Align(alignment: Alignment.centerLeft, child: titleWidget)),
            const SizedBox(width: 10),
            ?view(s.badge),
          ]),
          if (s.headline != null && row[s.headline!.name] != null) ...[
            const SizedBox(height: 10),
            Text('${row[s.headline!.name]}',
                maxLines: 2, overflow: TextOverflow.ellipsis, style: r.body(size: 16, weight: FontWeight.w600)),
          ],
          if (rest.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 14, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final f in rest)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('${f.label}  ', style: r.label),
                  FieldViews.build(context, f, row[f.name]),
                ]),
            ]),
          ],
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: pending
                  ? const PendingNote()
                  : Text(metaLine, style: r.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            if (s.flag != null && s.urgent(row)) ...[view(s.flag)!, const SizedBox(width: 10)],
            ?view(s.money),
          ]),
        ]),
      ),
    );
  }
}

class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton();

  @override
  Widget build(BuildContext context) => TicketCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _bar(context, 120, 26),
          const SizedBox(height: 12),
          _bar(context, 220, 14),
          const SizedBox(height: 10),
          _bar(context, 160, 12),
        ]),
      );

  Widget _bar(BuildContext context, double w, double h) => Container(
      width: w, height: h,
      decoration: BoxDecoration(color: context.tokens.muted, borderRadius: BorderRadius.circular(4)));
}
