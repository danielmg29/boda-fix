// The local store: the UI's ONLY source of truth.
//
// Every record of every model lives once in `records`, keyed by (model, id), as the JSON
// the server sent plus its version. A list on screen is a `query window`: an ordered list
// of IDs for one query, extended page by page. Writes waiting for the network live in
// `outbox_intents`. Four tables serve every model; adding a model adds nothing here.
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// One row per record of any model. (Named StoredRecord because Dart already has `Record`.)
@DataClassName('StoredRecord')
class Records extends Table {
  TextColumn get model => text()();
  TextColumn get id => text()();
  IntColumn get version => integer().withDefault(const Constant(0))();
  TextColumn get data => text()(); // the record's JSON
  TextColumn get pendingIntent => text().nullable()(); // a local change not yet on the server
  DateTimeColumn get viewedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {model, id};
}

class QueryWindows extends Table {
  TextColumn get model => text()();
  TextColumn get query => text()();
  IntColumn get position => integer()();
  TextColumn get recordId => text()();

  @override
  Set<Column<Object>> get primaryKey => {model, query, position};
}

class QueryCursors extends Table {
  TextColumn get model => text()();
  TextColumn get query => text()();
  TextColumn get cursor => text().nullable()(); // null = the end of the list was reached
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {model, query};
}

class OutboxIntents extends Table {
  TextColumn get id => text()(); // UUIDv7: time-ordered, and the Idempotency-Key
  TextColumn get model => text()();
  TextColumn get recordId => text()();
  TextColumn get action => text()(); // create | update | <command>
  TextColumn get payload => text()(); // only the changed fields
  IntColumn get baseVersion => integer().nullable()(); // sent as If-Match
  TextColumn get state => text()(); // pending | sending | conflict | failed | done
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextAttemptAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get error => text().nullable()(); // the server's message when it said no
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [Records, QueryWindows, QueryCursors, OutboxIntents])
class LocalStore extends _$LocalStore {
  /// drift_flutter opens the database on a background isolate, off the UI thread.
  LocalStore() : super(driftDatabase(name: 'boda_fix'));

  LocalStore.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  static const windowLimit = 500; // rows kept per list on the phone (Pillar 4: bounded)

  // ---------------------------------------------------------------- reading
  Stream<List<String>> watchIds(String model, String query) => (select(queryWindows)
        ..where((w) => w.model.equals(model) & w.query.equals(query))
        ..orderBy([(w) => OrderingTerm.asc(w.position)]))
      .map((w) => w.recordId)
      .watch();

  /// One record, as a stream. A row widget watches exactly one of these, so a change to one
  /// job rebuilds one row.
  Stream<Map<String, Object?>?> watchRecord(String model, String id) =>
      (select(records)..where((r) => r.model.equals(model) & r.id.equals(id)))
          .watchSingleOrNull()
          .map((r) => r == null ? null : _decode(r))
          .distinct(_sameRow);

  Future<Map<String, Object?>?> readRecord(String model, String id) async {
    final r = await (select(records)..where((r) => r.model.equals(model) & r.id.equals(id))).getSingleOrNull();
    return r == null ? null : _decode(r);
  }

  /// Records of a model whose JSON field equals a value: used for "parts used on this job".
  Stream<List<Map<String, Object?>>> watchWhere(String model, String field, String value) => customSelect(
        "SELECT * FROM records WHERE model = ? AND json_extract(data, '\$.$field') = ? "
        "OR (model = ? AND json_extract(data, '\$.$field.id') = ?) ORDER BY id",
        variables: [Variable.withString(model), Variable.withString(value), Variable.withString(model), Variable.withString(value)],
        readsFrom: {records},
      ).watch().map((rows) => [for (final row in rows) _decode(records.map(row.data))]);

  Future<String?> cursorFor(String model, String query) async =>
      (await (select(queryCursors)..where((c) => c.model.equals(model) & c.query.equals(query))).getSingleOrNull())
          ?.cursor;

  /// The lists of a model this phone keeps (one per filter), newest-used first is not
  /// needed: there are only ever a handful.
  Future<List<String>> windowQueries(String model) => (selectOnly(queryWindows, distinct: true)
        ..addColumns([queryWindows.query])
        ..where(queryWindows.model.equals(model)))
      .map((row) => row.read(queryWindows.query)!)
      .get();

  Future<bool> hasWindow(String model, String query) async =>
      (await (select(queryCursors)..where((c) => c.model.equals(model) & c.query.equals(query))).getSingleOrNull()) !=
      null;

  // ---------------------------------------------------------------- writing server data
  /// Saves a record from the server ONLY if it is newer than ours, and never over a local
  /// change that has not been sent yet. Events can arrive late or out of order; this is safe.
  Future<void> upsertServer(String model, Map<String, Object?> json) => write(
        'INSERT INTO records (model, id, version, data, pending_intent, viewed_at) VALUES (?, ?, ?, ?, NULL, ?) '
        'ON CONFLICT(model, id) DO UPDATE SET version = excluded.version, data = excluded.data '
        'WHERE excluded.version >= records.version AND records.pending_intent IS NULL',
        [model, json['id'], (json['version'] as num?)?.toInt() ?? 0, jsonEncode(json),
         DateTime.now().millisecondsSinceEpoch ~/ 1000],
        {records},
      );

  /// The first page of a list replaces the window; later pages extend it.
  Future<void> replaceWindow(String model, String query, List<Map<String, Object?>> rows, String? cursor) =>
      transaction(() async {
        // Rows saved on this phone but not yet on the server stay at the top of the list.
        final local = await customSelect(
          'SELECT id FROM records WHERE model = ? AND pending_intent IS NOT NULL '
          'AND id NOT IN (SELECT record_id FROM query_windows WHERE model = ? AND query = ?)',
          variables: [Variable.withString(model), Variable.withString(model), Variable.withString(query)],
          readsFrom: {records, queryWindows},
        ).get();
        final keepLocal = await (select(queryWindows)
              ..where((w) => w.model.equals(model) & w.query.equals(query))
              ..orderBy([(w) => OrderingTerm.asc(w.position)]))
            .get();
        final pendingIds = {
          for (final r in local) r.read<String>('id'),
          for (final w in keepLocal)
            if (await _isPending(model, w.recordId)) w.recordId,
        };
        await (delete(queryWindows)..where((w) => w.model.equals(model) & w.query.equals(query))).go();
        for (final r in rows) {
          await upsertServer(model, r);
        }
        final ids = [...pendingIds, ...rows.map((r) => r['id']! as String).where((id) => !pendingIds.contains(id))];
        await _writeWindow(model, query, ids, 0);
        await _saveCursor(model, query, cursor);
      });

  Future<void> appendWindow(String model, String query, List<Map<String, Object?>> rows, String? cursor) =>
      transaction(() async {
        for (final r in rows) {
          await upsertServer(model, r);
        }
        final existing = await (select(queryWindows)..where((w) => w.model.equals(model) & w.query.equals(query))).get();
        final have = {for (final w in existing) w.recordId};
        final next = existing.isEmpty ? 0 : existing.map((w) => w.position).reduce((a, b) => a > b ? a : b) + 1;
        await _writeWindow(model, query, [for (final r in rows) if (!have.contains(r['id'])) r['id']! as String], next);
        await _saveCursor(model, query, cursor);
        await _trim(model, query);
      });

  Future<void> removeRecord(String model, String id) => transaction(() async {
        await (delete(queryWindows)..where((w) => w.model.equals(model) & w.recordId.equals(id))).go();
        await (delete(records)..where((r) => r.model.equals(model) & r.id.equals(id))).go();
      });

  // ---------------------------------------------------------------- local changes
  /// Applies a change on the phone straight away, marked as waiting for the server.
  Future<void> applyOptimistic(String model, String id, Map<String, Object?> changes, String intentId,
      {bool isNew = false}) async {
    final current = await readRecord(model, id) ?? {'id': id};
    final merged = {...current, ...changes}..remove('_pending');
    await into(records).insertOnConflictUpdate(RecordsCompanion.insert(
      model: model,
      id: id,
      version: Value((current['version'] as num?)?.toInt() ?? 0),
      data: jsonEncode(merged),
      pendingIntent: Value(intentId),
    ));
    if (isNew) {
      // A new record appears at the top of every list of that model on this phone.
      final windows = await (selectOnly(queryWindows, distinct: true)
            ..addColumns([queryWindows.query])
            ..where(queryWindows.model.equals(model)))
          .map((row) => row.read(queryWindows.query)!)
          .get();
      for (final q in windows.isEmpty ? [''] : windows) {
        await write('UPDATE query_windows SET position = position + 1 WHERE model = ? AND query = ?', [model, q],
            {queryWindows});
        await into(queryWindows).insert(QueryWindowsCompanion.insert(model: model, query: q, position: 0, recordId: id),
            mode: InsertMode.insertOrReplace);
      }
    }
  }

  /// The server accepted the change: its answer replaces ours, and the record is clean again.
  /// Our OTHER waiting changes to the same record were made on top of this one, so they move
  /// to the new version too: your own earlier edit is not a conflict.
  Future<void> commitServerRecord(String model, String recordId, String intentId, Map<String, Object?> json) =>
      transaction(() async {
        final version = (json['version'] as num?)?.toInt();
        await (delete(outboxIntents)..where((i) => i.id.equals(intentId))).go();
        if (version != null) {
          await write(
            "UPDATE outbox_intents SET base_version = ? WHERE model = ? AND record_id = ? AND state IN ('pending', 'sending')",
            [version, model, recordId],
            {outboxIntents},
          );
        }
        await write(
          'UPDATE records SET pending_intent = NULL WHERE model = ? AND id = ? AND pending_intent = ?',
          [model, recordId, intentId],
          {records},
        );
        if (json['id'] != null) await upsertServer(model, json);
      });

  Future<void> deleteIntent(String id) => (delete(outboxIntents)..where((i) => i.id.equals(id))).go();

  Future<OutboxIntent?> intentFor(String model, String recordId) => (select(outboxIntents)
        ..where((i) => i.model.equals(model) & i.recordId.equals(recordId) & i.state.isIn(const ['conflict', 'failed']))
        ..limit(1))
      .getSingleOrNull();

  /// The phone's change was refused for good: put the server's version back.
  Future<void> dropOptimistic(String model, String id) =>
      write('UPDATE records SET pending_intent = NULL WHERE model = ? AND id = ?', [model, id], {records});

  // ---------------------------------------------------------------- outbox
  Future<void> insertIntent(OutboxIntentsCompanion intent) => into(outboxIntents).insert(intent);

  Future<List<OutboxIntent>> nextIntents({required int limit}) => (select(outboxIntents)
        ..where((i) => i.state.isIn(const ['pending', 'sending']) & i.nextAttemptAt.isSmallerOrEqualValue(DateTime.now()))
        ..orderBy([(i) => OrderingTerm.asc(i.id)])
        ..limit(limit))
      .get();

  Stream<int> watchPendingCount() {
    final count = outboxIntents.id.count();
    return (selectOnly(outboxIntents)
          ..addColumns([count])
          ..where(outboxIntents.state.isIn(const ['pending', 'sending'])))
        .map((row) => row.read(count) ?? 0)
        .watchSingle();
  }

  Stream<List<OutboxIntent>> watchProblems() =>
      (select(outboxIntents)..where((i) => i.state.isIn(const ['conflict', 'failed']))).watch();

  Future<int> outboxSize() async =>
      (await (select(outboxIntents)..where((i) => i.state.isNotIn(const ['done']))).get()).length;

  Future<void> setIntentState(String id, String state, {int? attempts, DateTime? nextAttemptAt, String? error}) =>
      (update(outboxIntents)..where((i) => i.id.equals(id))).write(OutboxIntentsCompanion(
        state: Value(state),
        attempts: attempts == null ? const Value.absent() : Value(attempts),
        nextAttemptAt: nextAttemptAt == null ? const Value.absent() : Value(nextAttemptAt),
        error: error == null ? const Value.absent() : Value(error),
      ));

  Future<void> clearAll() => transaction(() async {
        for (final t in allTables) {
          await delete(t).go();
        }
      });

  // ---------------------------------------------------------------- helpers
  Future<bool> _isPending(String model, String id) async =>
      (await (select(records)..where((r) => r.model.equals(model) & r.id.equals(id) & r.pendingIntent.isNotNull()))
          .getSingleOrNull()) !=
      null;

  Future<void> _writeWindow(String model, String query, List<String> ids, int start) async {
    await batch((b) {
      for (var i = 0; i < ids.length; i++) {
        b.insert(queryWindows, QueryWindowsCompanion.insert(model: model, query: query, position: start + i, recordId: ids[i]),
            mode: InsertMode.insertOrReplace);
      }
    });
  }

  Future<void> _saveCursor(String model, String query, String? cursor) => into(queryCursors).insertOnConflictUpdate(
      QueryCursorsCompanion.insert(model: model, query: query, cursor: Value(cursor), fetchedAt: DateTime.now()));

  Future<void> _trim(String model, String query) => write(
      'DELETE FROM query_windows WHERE model = ? AND query = ? AND position >= ?', [model, query, windowLimit],
      {queryWindows});

  /// Raw SQL that WRITES must say which tables it touched. customStatement() does not, so
  /// screens already watching those tables would never hear about the change: a job card
  /// would keep showing the old status after a sync. Every raw write goes through here.
  Future<void> write(String sql, List<Object?> args, Set<ResultSetImplementation<dynamic, dynamic>> tables) =>
      customUpdate(sql, variables: [for (final a in args) _variable(a)], updates: tables);

  static Variable<Object> _variable(Object? v) => switch (v) {
        null => const Variable<Object>(null),
        final String s => Variable.withString(s),
        final int i => Variable.withInt(i),
        final bool b => Variable.withBool(b),
        final DateTime d => Variable.withDateTime(d),
        _ => Variable.withString('$v'),
      };

  static Map<String, Object?> _decode(StoredRecord r) =>
      {...(jsonDecode(r.data) as Map).cast<String, Object?>(), '_pending': r.pendingIntent != null};

  static bool _sameRow(Map<String, Object?>? a, Map<String, Object?>? b) =>
      a == null || b == null ? a == b : jsonEncode(a) == jsonEncode(b);
}
