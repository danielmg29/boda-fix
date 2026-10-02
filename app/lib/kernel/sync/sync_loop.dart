// The sync loop: sends waiting intents in order, and decides what each answer means.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../net/api_client.dart';
import '../result.dart';
import '../store/database.dart';

class SyncLoop {
  SyncLoop(this.store, this.api);

  final LocalStore store;
  final ApiClient api;

  static const maxAttempts = 8;
  static const batch = 20; // bounded work per pass
  bool _running = false;

  /// Returns false when it stopped because the network is gone.
  Future<bool> drain() async {
    if (_running || api.tenant == null) return true;
    _running = true;
    try {
      while (true) {
        final intents = await store.nextIntents(limit: batch);
        if (intents.isEmpty) return true;
        for (final intent in intents) {
          final ok = await _sendOne(intent);
          if (!ok) return false;
        }
      }
    } finally {
      _running = false;
    }
  }

  Future<bool> _sendOne(OutboxIntent intent) async {
    await store.setIntentState(intent.id, 'sending');
    if (intent.action == 'upload') return _upload(intent);
    var base = intent.baseVersion;
    if ((base == null || base == 0) && intent.action != 'create') {
      // Edited before its create reached the server: the version we saw is the one it has now.
      base = (await store.readRecord(intent.model, intent.recordId))?['version'] as int?;
    }
    final result = await api.send(WriteRequest(
      id: intent.id,
      model: intent.model,
      recordId: intent.recordId,
      action: intent.action,
      payload: (jsonDecode(intent.payload) as Map).cast<String, Object?>(),
      baseVersion: intent.action == 'create' ? null : base,
    ));
    switch (result) {
      case Ok(:final value):
        await store.commitServerRecord(intent.model, intent.recordId, intent.id, value);
        return true;
      case Err(:final failure) when failure.code == FailureCode.conflict:
        await store.setIntentState(intent.id, 'conflict', error: failure.message);
        return true;
      case Err(:final failure)
          when failure.retryable || failure.code == FailureCode.network || failure.code == FailureCode.timeout:
        final attempts = intent.attempts + 1;
        if (attempts >= maxAttempts) {
          await store.setIntentState(intent.id, 'failed', attempts: attempts, error: failure.message);
          return true;
        }
        final wait = Duration(seconds: min(600, 5 * pow(2, attempts).toInt()));
        await store.setIntentState(intent.id, 'pending', attempts: attempts, nextAttemptAt: DateTime.now().add(wait));
        return !(failure.code == FailureCode.network || failure.code == FailureCode.timeout);
      case Err(:final failure):
        // Validation, permission, not found: only a person can fix this.
        final detail = failure.fields.isEmpty
            ? failure.message
            : failure.fields.entries.map((e) => e.value.join(' ')).join(' ');
        await store.setIntentState(intent.id, 'failed', error: detail);
        return true;
    }
  }

  /// A photo waiting in the outbox. Same rules as any write: retry on network trouble with
  /// a growing pause, give up (and tell the person) only on an answer that will never change.
  Future<bool> _upload(OutboxIntent intent) async {
    final p = (jsonDecode(intent.payload) as Map).cast<String, Object?>();
    final file = File(p['path']! as String);
    if (!file.existsSync()) {
      await store.setIntentState(intent.id, 'failed', error: 'The photo is no longer on this phone.');
      return true;
    }
    final result = await api.upload(intent.recordId, await file.readAsBytes(), p['filename']! as String);
    switch (result) {
      case Ok():
        await store.deleteIntent(intent.id);
        return true;
      case Err(:final failure)
          when failure.retryable || failure.code == FailureCode.network || failure.code == FailureCode.timeout:
        final attempts = intent.attempts + 1;
        final wait = Duration(seconds: min(600, 5 * pow(2, attempts).toInt()));
        await store.setIntentState(intent.id, attempts >= maxAttempts ? 'failed' : 'pending',
            attempts: attempts, nextAttemptAt: DateTime.now().add(wait), error: failure.message);
        return !(failure.code == FailureCode.network || failure.code == FailureCode.timeout);
      case Err(:final failure):
        await store.setIntentState(intent.id, 'failed', error: failure.message);
        return true;
    }
  }
}
