// The field registry, read side: one builder per contract WIDGET name.
//
// The backend says a field is a "plate", a "status", a "currency". The phone looks the
// word up here and gets a widget. A new field on the server shows up on the phone with
// no Dart change, as long as its widget word is known; an unknown word falls back to text.
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../app/env.dart';
import '../../../theme/recipes.dart';
import '../../contract/meta.dart';
import '../../contract/records.dart';
import '../../media/photos.dart';
import '../format.dart';
import '../primitives/primitives.dart';

typedef FieldViewBuilder = Widget Function(BuildContext context, FieldMeta field, Object? value, {bool large});

class FieldViews {
  FieldViews._();

  static final Map<String, FieldViewBuilder> _builders = {
    'plate': _plate,
    'status': _status,
    'select': _choice,
    'currency': _money,
    'relative-time': _relative,
    'datetime': _dateTime,
    'relation': _relation,
    'phone': _phone,
    'code': _code,
    'quantity': _quantity,
    'number': _quantity,
    'image': _image,
    'status-boolean': _boolean,
    'textarea': _text,
    'text': _text,
    'email': _text,
  };

  /// Features may add or replace a builder (a configured screen, Chapter 18).
  static void register(String widget, FieldViewBuilder builder) => _builders[widget] = builder;

  static Widget build(BuildContext context, FieldMeta field, Object? value, {bool large = false}) {
    if (value == null || (value is String && value.isEmpty)) {
      return Text('-', style: context.recipe.meta);
    }
    final builder = _builders[field.widget] ?? _text;
    return builder(context, field, value, large: large);
  }

  /// The plain words for a value: used for semantics, search and the SMS preview.
  static String text(FieldMeta field, Object? value) {
    if (value == null) return '';
    return switch (field.widget) {
      'select' || 'status' => field.choice(value)?.label ?? '$value',
      'currency' => '${field.currency ?? 'KES'} ${formatMoney('$value')}',
      'relation' => RelationRef.maybe(value)?.display ?? '',
      'relative-time' => relativeTime(DateTime.tryParse('$value')),
      'phone' => formatPhone('$value'),
      _ => '$value',
    };
  }
}

Widget _text(BuildContext context, FieldMeta f, Object? v, {bool large = false}) =>
    Text('$v', style: context.recipe.body(size: large ? 16 : 15));

Widget _plate(BuildContext context, FieldMeta f, Object? v, {bool large = false}) =>
    NumberPlate('$v', size: large ? 30 : 21);

Widget _status(BuildContext context, FieldMeta f, Object? v, {bool large = false}) {
  final c = f.choice(v);
  return StatusStamp(label: c?.label ?? '$v', tone: c?.tone ?? Tone.neutral, size: large ? 16 : 12);
}

/// A choice that is not the status: a small tinted pill ("Urgent", "M-Pesa").
Widget _choice(BuildContext context, FieldMeta f, Object? v, {bool large = false}) {
  final c = f.choice(v);
  return TonePill(label: c?.label ?? '$v', tone: c?.tone ?? Tone.neutral);
}

Widget _money(BuildContext context, FieldMeta f, Object? v, {bool large = false}) =>
    Money('$v', currency: f.currency ?? 'KES', size: large ? 30 : 17);

Widget _relative(BuildContext context, FieldMeta f, Object? v, {bool large = false}) {
  final at = DateTime.tryParse('$v');
  return Tooltip(
    message: at == null ? '' : dateTime(at),
    child: Text(relativeTime(at), style: context.recipe.meta),
  );
}

Widget _dateTime(BuildContext context, FieldMeta f, Object? v, {bool large = false}) {
  final at = DateTime.tryParse('$v');
  return Text(at == null ? '$v' : dateTime(at), style: context.recipe.body());
}

Widget _relation(BuildContext context, FieldMeta f, Object? v, {bool large = false}) {
  final ref = RelationRef.maybe(v);
  return Row(mainAxisSize: MainAxisSize.min, children: [
    Initials(ref?.display ?? '?'),
    const SizedBox(width: 8),
    Flexible(child: Text(ref?.display ?? '-', style: context.recipe.body(weight: FontWeight.w600))),
  ]);
}

Widget _phone(BuildContext context, FieldMeta f, Object? v, {bool large = false}) => Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.phone_rounded, size: 16, color: context.tokens.mutedForeground),
      const SizedBox(width: 6),
      Text(formatPhone('$v'), style: context.recipe.figure(large ? 20 : 16, weight: FontWeight.w700)),
    ]);

/// Job numbers: OTM-0042, stamped like a duplicate-book serial.
Widget _code(BuildContext context, FieldMeta f, Object? v, {bool large = false}) => Text('No. $v',
    style: context.recipe.figure(large ? 18 : 14, color: context.tokens.mutedForeground, weight: FontWeight.w700));

Widget _quantity(BuildContext context, FieldMeta f, Object? v, {bool large = false}) => Text(
    f.unit == null ? '$v' : '$v ${f.unit}',
    style: context.recipe.figure(large ? 26 : 17));

Widget _boolean(BuildContext context, FieldMeta f, Object? v, {bool large = false}) {
  final on = v == true || v == 'true' || v == 'True';
  return TonePill(label: on ? 'Active' : 'Inactive', tone: on ? Tone.success : Tone.neutral);
}

Widget _image(BuildContext context, FieldMeta f, Object? v, {bool large = false}) {
  final size = large ? 220.0 : 56.0;
  final local = LocalPhoto.fromPath(v);
  if (local != null) {
    // Still on the phone, waiting for the outbox: show the file itself.
    return ClipRRect(
      borderRadius: BorderRadius.circular(context.tokens.radiusBase),
      child: Image.file(File(local.path),
          width: large ? double.infinity : size, height: size, fit: BoxFit.cover, semanticLabel: '${f.label} photo'),
    );
  }
  final url = mediaUrl('$v');
  return ClipRRect(
    borderRadius: BorderRadius.circular(context.tokens.radiusBase),
    child: Image.network(url,
        width: large ? double.infinity : size,
        height: size,
        fit: BoxFit.cover,
        semanticLabel: '${f.label} photo',
        errorBuilder: (context, _, _) => Container(
              width: large ? double.infinity : size,
              height: size,
              color: context.tokens.muted,
              alignment: Alignment.center,
              child: Icon(Icons.image_not_supported_outlined, color: context.tokens.mutedForeground),
            )),
  );
}

/// A stored media key ("uploads/otieno-motors/0199....jpg") or a local file path.
String mediaUrl(String key) =>
    key.startsWith('http') ? key : '${Env.apiUrl}${Contract.current.mediaBase}$key';

/// A soft pill tinted with a tone. Used for every choice that is not the main status.
class TonePill extends StatelessWidget {
  const TonePill({super.key, required this.label, required this.tone, this.icon});

  final String label;
  final Tone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.recipe.tone(tone);
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 4, 10, 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: context.recipe.dark ? .22 : .12),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: c.withValues(alpha: .45)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 14, color: c), const SizedBox(width: 4)],
        Text(label, style: context.recipe.body(size: 12.5, weight: FontWeight.w700, color: c)),
      ]),
    );
  }
}

/// Round initials for a person ("Brian Mutua" -> "BM"), in the garage's deep colour.
class Initials extends StatelessWidget {
  const Initials(this.name, {super.key, this.size = 26});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final letters = parts.isEmpty ? '?' : parts.take(2).map((p) => p[0].toUpperCase()).join();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: context.recipe.dark ? t.accent : t.primaryDeep),
        child: Text(letters,
            style: context.recipe.figure(size * .42,
                color: context.recipe.dark ? t.accentForeground : t.primaryForeground)),
      ),
    );
  }
}
