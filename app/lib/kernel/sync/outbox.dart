// The client outbox, a mirror of the server's transactional outbox (Book 1).
//
// EVERY write - online or offline - is first saved here as an INTENT, in the same local
// transaction that shows the change on screen. The sync loop sends intents in order.
// Each intent carries its own ID, which is also its Idempotency-Key: a retry can never
// create a second job.
import 'dart:convert';

import 'package:drift/drift.dart' show Value;

import '../concurrency/ids.dart';
import '../concurrency/serial_executor.dart';
import '../result.dart';
import '../store/database.dart';

class Outbox {
  Outbox(this.store, this.executor, {required this.kick});

  final LocalStore store;
  final SerialExecutor executor;
  final void Function() kick; // "try to send now"; the sync loop decides if it can

  static const maxPending = 1000; // bounded: a phone offline for a month still has a limit

  /// `changes` is what the server receives. `shown` overrides what the phone displays
  /// meanwhile: a mechanic is sent as an ID but shown as {"id": ..., "display": "Brian"}.
  Future<Result<String>> enqueue({
    required String model,
    required String recordId,
    required String action,
    required Map<String, Object?> changes,
    required int? baseVersion,
    bool optimistic = true,
    Map<String, Object?> shown = const {},
  }) {
    return executor.run('$model:$recordId', () async {
      if (await store.outboxSize() >= maxPending) {
        return const Err(AppFailure(FailureCode.limitExceeded,
            'Too many changes are waiting for the network. Connect to sync before adding more.'));
      }
      final intentId = newId();
      await store.transaction(() async {
        if (optimistic) {
          await store.applyOptimistic(model, recordId, {...changes, ...shown}, intentId, isNew: action == 'create');
        } else {
          // A command: we cannot guess its result, so we only mark the record as waiting.
          await store.write('UPDATE records SET pending_intent = ? WHERE model = ? AND id = ?',
              [intentId, model, recordId], {store.records});
        }
        await store.insertIntent(OutboxIntentsCompanion.insert(
          id: intentId,
          model: model,
          recordId: recordId,
          action: action,
          payload: jsonEncode(changes),
          baseVersion: Value(baseVersion),
          state: 'pending',
        ));
      });
      kick();
      return Ok(intentId);
    });
  }

  /// "Use theirs": forget my change and show the server's version again.
  Future<void> discard(OutboxIntent intent) => executor.run('${intent.model}:${intent.recordId}', () async {
        await store.transaction(() async {
          await store.deleteIntent(intent.id);
          if (intent.action == 'create') {
            await store.removeRecord(intent.model, intent.recordId);
          } else {
            await store.dropOptimistic(intent.model, intent.recordId);
          }
        });
      });

  /// "Keep mine": send my change again, on top of the server's newest version.
  Future<void> retryOnTop(OutboxIntent intent, int serverVersion) =>
      executor.run('${intent.model}:${intent.recordId}', () async {
        await store.setIntentState(intent.id, 'pending', attempts: 0, nextAttemptAt: DateTime.now());
        await store.write('UPDATE outbox_intents SET base_version = ? WHERE id = ?', [serverVersion, intent.id],
            {store.outboxIntents});
        kick();
      });
}
