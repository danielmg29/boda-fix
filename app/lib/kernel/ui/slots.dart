// Slots: the named places on a card, and which field fills each one.
//
// The contract never says "put the plate top-left". It says "plate is the display field",
// "fault is title-secondary", "status is a status". This file turns those facts into
// slots, ONCE per model, and every card, row and detail header reads the same slots.
import '../contract/meta.dart';

class Slots {
  Slots._(this.title, this.badge, this.headline, this.subtitle, this.time, this.money, this.flag, this.code);

  final FieldMeta? title; //    the display field: what a person calls this record
  final FieldMeta? badge; //    the status stamp
  final FieldMeta? headline; // role "title-secondary": the line you read first under the title
  final FieldMeta? subtitle; // role "subtitle": who it belongs to
  final FieldMeta? time; //     the first relative time in the list fields
  final FieldMeta? money; //    the first currency in the list fields
  final FieldMeta? flag; //     a choice whose value can be "danger": urgent work
  final FieldMeta? code; //     a reference number (OTM-0042)

  static final _cache = <String, Slots>{};

  static Slots of(ModelMeta m) => _cache[m.key] ??= _derive(m);

  static Slots _derive(ModelMeta m) {
    final listed = [for (final n in m.listFields) ?m.field(n)];
    FieldMeta? first(bool Function(FieldMeta f) test, [List<FieldMeta>? from]) =>
        (from ?? m.fields).where(test).firstOrNull;
    return Slots._(
      m.field(m.displayField),
      first((f) => f.widget == 'status' || f.widget == 'status-boolean'),
      first((f) => f.role == 'title-secondary'),
      first((f) => f.role == 'subtitle'),
      first((f) => f.widget == 'relative-time', listed),
      first((f) => f.widget == 'currency', listed),
      first((f) => f.widget == 'select' && f.choices.any((c) => c.tone.name == 'danger'), listed),
      first((f) => f.widget == 'code'),
    );
  }

  /// True when the flag field holds its danger choice.
  bool urgent(Map<String, Object?> row) => flag?.choice(row[flag!.name])?.tone.name == 'danger';

  /// The list fields no slot has used yet: shown as small "label: value" pairs.
  List<FieldMeta> rest(ModelMeta m) {
    final used = {title, badge, headline, subtitle, time, money, flag, code}.nonNulls.map((f) => f.name).toSet();
    return [for (final n in m.listFields) if (!used.contains(n)) ?m.field(n)];
  }
}
