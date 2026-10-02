// The state of one form: what the person typed, what changed, and what is wrong.
//
// A ChangeNotifier, not a provider: a form lives exactly as long as its screen, and the
// screen disposes it. Only CHANGED fields are sent, so two people editing different fields
// of the same job never collide (the server merges field by field, Book 1 Chapter 9).
import 'package:flutter/foundation.dart';

import '../../contract/meta.dart';
import '../../contract/records.dart';
import '../../result.dart';

class FormController extends ChangeNotifier {
  FormController(this.model, {Map<String, Object?>? initial, required List<FieldMeta> fields})
      : _initial = {...?initial},
        _values = {...?initial},
        _fields = fields {
    if (initial == null) {
      for (final f in fields) {
        if (f.defaultValue != null) _values[f.name] = f.defaultValue;
      }
    }
  }

  final ModelMeta model;
  final Map<String, Object?> _initial;
  final Map<String, Object?> _values;
  final List<FieldMeta> _fields;
  final Map<String, List<String>> _errors = {};
  bool _submitted = false;

  bool get isNew => _initial['id'] == null;
  List<FieldMeta> get fields => _fields;
  Object? value(String name) => _values[name];
  List<String> errorsFor(String name) => _errors[name] ?? const [];

  void set(String name, Object? value) {
    _values[name] = value;
    if (_submitted) _check(name);
    notifyListeners();
  }

  /// The changed fields, in the shape the SERVER wants: relations become plain IDs.
  Map<String, Object?> get changes => {
        for (final f in _fields)
          if (isNew ? _values[f.name] != null : !_same(_values[f.name], _initial[f.name]))
            f.name: _wire(f, _values[f.name]),
      };

  /// The same changes in the shape the PHONE shows while waiting: relations keep a name.
  Map<String, Object?> get shown => {
        for (final f in _fields)
          if (f.type == 'relation' && changes.containsKey(f.name)) f.name: _values[f.name],
      };

  bool get dirty => changes.isNotEmpty;

  /// Runs the copy of the server's rules. Returns true when the form may be sent.
  bool validate() {
    _submitted = true;
    _errors.clear();
    for (final f in _fields) {
      _check(f.name);
    }
    notifyListeners();
    return _errors.isEmpty;
  }

  /// The server said no: show its words under the right fields. The server always wins.
  void showServerErrors(AppFailure failure) {
    _errors
      ..clear()
      ..addAll(failure.fields);
    notifyListeners();
  }

  void _check(String name) {
    final f = _fields.where((f) => f.name == name).firstOrNull;
    if (f == null) return;
    final v = _values[name];
    final problems = f.validate(f.type == 'relation' ? RelationRef.maybe(v)?.id : v);
    if (problems.isEmpty) {
      _errors.remove(name);
    } else {
      _errors[name] = problems;
    }
  }

  static Object? _wire(FieldMeta f, Object? v) {
    if (f.type == 'relation') return RelationRef.maybe(v)?.id ?? v;
    if (v is String) return v.trim();
    return v;
  }

  static bool _same(Object? a, Object? b) {
    final ra = RelationRef.maybe(a), rb = RelationRef.maybe(b);
    if (ra != null || rb != null) return ra?.id == rb?.id;
    return '${a ?? ''}' == '${b ?? ''}';
  }
}
