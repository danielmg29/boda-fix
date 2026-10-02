// Small value types that generated record views use.

/// A link to another record, as the server sends it: {"id": ..., "display": "Brian Mutua"}.
class RelationRef {
  const RelationRef(this.id, this.display);

  final String id;
  final String display;

  static RelationRef? maybe(Object? v) {
    if (v is Map && v['id'] != null) return RelationRef(v['id'].toString(), (v['display'] ?? '').toString());
    return null;
  }
}
