// Turns contract/ac-contract.json (exported by the backend) into lib/contract/contract.g.dart.
//
//   dart run tool/gen_contract.dart
//
// It writes three things:
//   1. the contract itself, as a constant string the kernel reads once at start-up;
//   2. one EXTENSION TYPE per model: typed getters over the JSON map that is already in
//      the local store (no copying, no hand-written model classes);
//   3. one enum per choice field, with each value's label and tone.
// The web reads the same JSON file. One artefact, two generators.
import 'dart:convert';
import 'dart:io';

void main() {
  final raw = File('../contract/ac-contract.json').readAsStringSync();
  final contract = jsonDecode(raw) as Map<String, dynamic>;
  final meta = contract['meta'] as Map<String, dynamic>;
  final version = meta['contractVersion'] as String;
  final models = (contract['models'] as Map<String, dynamic>).cast<String, Map<String, dynamic>>();

  final out = StringBuffer()
    ..writeln('// AUTO-GENERATED from contract/ac-contract.json $version by tool/gen_contract.dart - do not edit.')
    ..writeln('// ignore_for_file: type=lint')
    ..writeln("import '../kernel/contract/records.dart';")
    ..writeln("import '../theme/recipes.dart';")
    ..writeln()
    ..writeln("const contractVersion = '$version';")
    ..writeln('const contractMajor = ${version.split('.').first};')
    ..writeln()
    ..writeln('/// The whole contract. Read once by Contract.current.')
    ..writeln("const contractJson = r'''")
    ..writeln(const JsonEncoder.withIndent(' ').convert(contract))
    ..writeln("''';");

  for (final entry in models.entries) {
    final type = pascal(entry.key);
    final fields = (entry.value['fields'] as List).cast<Map<String, dynamic>>();
    out
      ..writeln()
      ..writeln('/// A ${entry.value['label']} record: typed reads over the stored JSON.')
      ..writeln('extension type $type(Map<String, Object?> json) {')
      ..writeln("  String get id => json['id']! as String;")
      ..writeln("  int? get version => json['version'] as int?;")
      ..writeln("  Set<String> get can => {...((json['_can'] as List?) ?? const []).cast<String>()};")
      ..writeln("  bool get pending => json['_pending'] == true;");
    for (final f in fields) {
      final name = f['name'] as String;
      if (name == 'id' || name == 'version') continue;
      out.writeln('  ${getter(type, f)}');
    }
    out.writeln('}');
    for (final f in fields.where((f) => f['type'] == 'enum')) {
      out.writeln(enumFor(type, f));
    }
  }
  File('lib/contract/contract.g.dart')
    ..createSync(recursive: true)
    ..writeAsStringSync(out.toString());
  stdout.writeln('wrote lib/contract/contract.g.dart (contract $version, ${models.length} models)');
}

String getter(String owner, Map<String, dynamic> f) {
  final name = f['name'] as String;
  final prop = camel(name);
  final key = "json['$name']";
  return switch (f['type']) {
    'string' || 'text' || 'email' || 'uuid' => 'String? get $prop => $key as String?;',
    'integer' => 'int? get $prop => ($key as num?)?.toInt();',
    // Money and other decimals stay exact strings ("1050.00"); they never become doubles.
    'decimal' => 'String? get $prop => $key as String?;',
    'boolean' => 'bool? get $prop => $key as bool?;',
    'date' || 'datetime' => 'DateTime? get $prop => DateTime.tryParse(($key as String?) ?? \'\');',
    'enum' => '$owner${pascal(name)}? get $prop => $owner${pascal(name)}.parse($key as String?);',
    'relation' => 'RelationRef? get $prop => RelationRef.maybe($key);',
    _ => 'Object? get $prop => $key;',
  };
}

String enumFor(String owner, Map<String, dynamic> f) {
  final type = '$owner${pascal(f['name'] as String)}';
  final choices = (f['choices'] as List).cast<Map<String, dynamic>>();
  final b = StringBuffer()..writeln('\nenum $type {');
  for (final c in choices) {
    final value = c['value'].toString();
    b.writeln("  ${safeIdent(camel(value))}('$value', '${escape(c['label'] as String)}', Tone.${c['tone'] ?? 'neutral'}),");
  }
  b
    ..writeln('  ;')
    ..writeln('  const $type(this.value, this.label, this.tone);')
    ..writeln('  final String value;')
    ..writeln('  final String label;')
    ..writeln('  final Tone tone;')
    ..writeln('  static $type? parse(String? v) {')
    ..writeln('    for (final e in values) {')
    ..writeln('      if (e.value == v) return e;')
    ..writeln('    }')
    ..writeln('    return null;')
    ..writeln('  }')
    ..writeln('}');
  return b.toString();
}

const _reserved = {'new', 'default', 'class', 'enum', 'in', 'is', 'switch', 'case', 'values', 'index', 'name'};

String safeIdent(String s) {
  var v = s.isEmpty ? 'empty' : s;
  if (RegExp(r'^[0-9]').hasMatch(v)) v = 'v$v';
  return _reserved.contains(v) ? '${v}Value' : v;
}

String escape(String s) => s.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$');

String pascal(String s) => s.split(RegExp(r'[_\-]')).map((p) => p.isEmpty ? '' : p[0].toUpperCase() + p.substring(1)).join();

String camel(String s) {
  final p = pascal(s);
  return p.isEmpty ? p : p[0].toLowerCase() + p.substring(1);
}
