// The contract, read once at start-up into typed Dart objects.
//
// contract.g.dart (generated from contract/ac-contract.json) carries the JSON and the
// typed record views. This file turns the JSON into ModelMeta, FieldMeta and ActionMeta,
// which every projected widget reads. Nothing here names a model.
import 'dart:convert';

import '../../contract/contract.g.dart' as generated;
import '../../theme/recipes.dart';

class Choice {
  const Choice(this.value, this.label, this.tone);
  final String value;
  final String label;
  final Tone tone;
}

class FieldMeta {
  FieldMeta(Map<String, dynamic> j)
      : name = j['name'] as String,
        type = j['type'] as String,
        widget = j['widget'] as String,
        label = j['label'] as String,
        required = j['required'] == true,
        readOnly = j['readOnly'] == true,
        help = j['help'] as String?,
        group = j['group'] as String?,
        weight = (j['weight'] as num?)?.toInt() ?? 500,
        maxLength = (j['maxLength'] as num?)?.toInt(),
        min = j['min'] as String?,
        max = j['max'] as String?,
        unit = j['unit'] as String?,
        currency = j['currency'] as String?,
        pattern = j['pattern'] == null ? null : RegExp(j['pattern'] as String),
        patternMessage = j['patternMessage'] as String?,
        filter = ((j['filter'] as List?) ?? const []).cast<String>(),
        role = j['role'] as String?,
        defaultValue = j['default'],
        relationModel = (j['relation'] as Map?)?['model'] as String?,
        relationFilter = ((j['relation'] as Map?)?['filter'] as Map?)?.cast<String, Object?>() ?? const {},
        fieldPolicy = ((j['fieldPolicy'] as Map?)?.cast<String, Object?>()) ?? const {},
        choices = [
          for (final c in (j['choices'] as List?) ?? const [])
            Choice((c as Map)['value'].toString(), c['label'] as String, toneFromName(c['tone'] as String?)),
        ];

  final String name;
  final String type;
  final String widget;
  final String label;
  final bool required;
  final bool readOnly;
  final String? help;
  final String? group;
  final int weight;
  final int? maxLength;
  final String? min;
  final String? max;
  final String? unit;
  final String? currency;
  final RegExp? pattern;
  final String? patternMessage;
  final List<String> filter;
  final String? role;
  final Object? defaultValue;
  final String? relationModel;
  final Map<String, Object?> relationFilter;
  final Map<String, Object?> fieldPolicy;
  final List<Choice> choices;

  Choice? choice(Object? value) {
    for (final c in choices) {
      if (c.value == value?.toString()) return c;
    }
    return null;
  }

  /// A COPY of the server's rules for instant feedback. The server's answer always wins.
  List<String> validate(Object? value) {
    final text = value?.toString().trim() ?? '';
    final problems = <String>[];
    if (required && text.isEmpty) return ['This field is required.'];
    if (text.isEmpty) return problems;
    if (maxLength != null && text.length > maxLength!) problems.add('Use at most $maxLength characters.');
    if (pattern != null && !pattern!.hasMatch(text)) problems.add(patternMessage ?? 'Check the format.');
    if (type == 'decimal' || type == 'integer') {
      final n = num.tryParse(text);
      if (n == null) {
        problems.add('Enter a number.');
      } else {
        if (min != null && n < num.parse(min!)) problems.add('Must be at least $min.');
        if (max != null && n > num.parse(max!)) problems.add('Must be at most $max.');
      }
    }
    return problems;
  }
}

class ActionMeta {
  ActionMeta(Map<String, dynamic> j)
      : name = j['name'] as String,
        kind = j['kind'] as String,
        label = j['label'] as String,
        policy = j['policy'] as String,
        tone = toneFromName(j['tone'] as String?),
        icon = j['icon'] as String? ?? 'play',
        confirm = j['confirm'] as String?,
        online = j['online'] == true,
        input = ((j['input'] as List?) ?? const []).cast<String>(),
        when = ((j['when'] as Map?) ?? const {})
            .map((k, v) => MapEntry(k as String, (v as List).map((e) => e.toString()).toList()));

  final String name;
  final String kind; // create | update | command | export
  final String label;
  final String policy;
  final Tone tone;
  final String icon;
  final String? confirm;
  final bool online; // never queued on the phone
  final List<String> input;
  final Map<String, List<String>> when;

  bool allowedIn(Map<String, Object?> record) =>
      when.entries.every((w) => w.value.contains('${record[w.key]}'));
}

class ModelMeta {
  ModelMeta(Map<String, dynamic> j)
      : key = j['key'] as String,
        label = j['label'] as String,
        labelPlural = j['labelPlural'] as String,
        displayField = j['displayField'] as String,
        icon = j['icon'] as String? ?? 'circle',
        navWeight = (j['navWeight'] as num?)?.toInt() ?? 50,
        appendOnly = j['appendOnly'] == true,
        offline = j['offline'] == true,
        listFields = (((j['list'] as Map)['fields']) as List).cast<String>(),
        defaultPageSize = ((j['list'] as Map)['defaultPageSize'] as num).toInt(),
        maxPageSize = ((j['list'] as Map)['maxPageSize'] as num).toInt(),
        search = ((j['search'] as List?) ?? const []).cast<String>(),
        topic = (j['events'] as Map?)?['topic'] as String?,
        fields = [for (final f in j['fields'] as List) FieldMeta((f as Map).cast<String, dynamic>())],
        actions = [for (final a in j['actions'] as List) ActionMeta((a as Map).cast<String, dynamic>())];

  final String key;
  final String label;
  final String labelPlural;
  final String displayField;
  final String icon;
  final int navWeight;
  final bool appendOnly;
  final bool offline;
  final List<String> listFields;
  final int defaultPageSize;
  final int maxPageSize;
  final List<String> search;
  final String? topic;
  final List<FieldMeta> fields;
  final List<ActionMeta> actions;

  late final Map<String, FieldMeta> _byName = {for (final f in fields) f.name: f};

  FieldMeta? field(String name) => _byName[name];

  ActionMeta? action(String name) {
    for (final a in actions) {
      if (a.name == name) return a;
    }
    return null;
  }

  List<ActionMeta> get commands => actions.where((a) => a.kind == 'command').toList();

  /// The fields a form shows: writable, not hidden, in weight order.
  List<FieldMeta> formFields(bool Function(String permission) can) => fields
      .where((f) => !f.readOnly && f.widget != 'hidden')
      .where((f) => f.fieldPolicy['write'] == null || can(f.fieldPolicy['write']! as String))
      .toList()
    ..sort((a, b) => a.weight.compareTo(b.weight));
}

class StatItem {
  StatItem(Map<String, dynamic> j)
      : key = j['key'] as String,
        label = j['label'] as String,
        format = j['format'] as String? ?? 'integer',
        tone = toneFromName(j['tone'] as String?),
        currency = j['currency'] as String?;
  final String key;
  final String label;
  final String format;
  final Tone tone;
  final String? currency;
}

class StatMeta {
  StatMeta(Map<String, dynamic> j)
      : name = j['name'] as String,
        model = j['model'] as String,
        label = j['label'] as String,
        items = [for (final i in j['items'] as List) StatItem((i as Map).cast<String, dynamic>())];
  final String name;
  final String model;
  final String label;
  final List<StatItem> items;
}

class RoleMeta {
  RoleMeta(Map<String, dynamic> j)
      : name = j['name'] as String,
        label = j['label'] as String,
        permissions = ((j['permissions'] as List).cast<String>()).toSet();
  final String name;
  final String label;
  final Set<String> permissions;

  bool has(String permission) {
    final prefix = '${permission.split('.').first}.*';
    return permissions.contains('*') || permissions.contains(permission) || permissions.contains(prefix);
  }
}

class Contract {
  Contract(Map<String, dynamic> j)
      : version = ((j['meta'] as Map)['contractVersion']) as String,
        apiBase = ((j['meta'] as Map)['apiBase']) as String,
        mediaBase = ((j['meta'] as Map)['mediaBase'] as String?) ?? '/media/',
        maxUploadBytes = (((j['limits'] as Map)['maxUploadBytes'] as num?) ?? 5242880).toInt(),
        models = {
          for (final e in (j['models'] as Map).entries)
            e.key as String: ModelMeta((e.value as Map).cast<String, dynamic>()),
        },
        stats = {
          for (final e in ((j['stats'] as Map?) ?? const {}).entries)
            e.key as String: StatMeta((e.value as Map).cast<String, dynamic>()),
        },
        roles = {
          for (final r in ((j['policies'] as Map)['roles'] as List))
            ((r as Map)['name'] as String): RoleMeta(r.cast<String, dynamic>()),
        },
        errors = ((j['errors'] as Map?) ?? const {}).map((k, v) => MapEntry(
            k as String, ((v as Map)['message'] as String?) ?? 'Something went wrong.'));

  final String version;
  final String apiBase;
  final String mediaBase;
  final int maxUploadBytes;
  final Map<String, ModelMeta> models;
  final Map<String, StatMeta> stats;
  final Map<String, RoleMeta> roles;
  final Map<String, String> errors;

  int get major => int.parse(version.split('.').first);

  /// Models in navigation order (the contract's navWeight, like the web).
  List<ModelMeta> get navigation => models.values.toList()..sort((a, b) => a.navWeight.compareTo(b.navWeight));

  static final Contract current = Contract(jsonDecode(generated.contractJson) as Map<String, dynamic>);
}

ModelMeta metaOf(String key) => Contract.current.models[key]!;
