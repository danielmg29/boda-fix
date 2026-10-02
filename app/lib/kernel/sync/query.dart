/// A list query as a canonical string: the same filters always give the same key, so the
/// phone stores ONE window per list, whatever order the filters were added in.
String canonicalQuery(Map<String, String> params) {
  final keys = params.keys.where((k) => params[k]!.isNotEmpty).toList()..sort();
  return keys.map((k) => '$k=${Uri.encodeQueryComponent(params[k]!)}').join('&');
}

Map<String, String> parseQuery(String query) => query.isEmpty ? {} : Uri.splitQueryString(query);
