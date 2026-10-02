// Background sync: the outbox keeps draining when the app is closed.
//
// Brian saves three jobs in the basement workshop, puts the phone in his pocket and goes
// home. Android's WorkManager wakes a small, separate copy of the app when the phone has a
// network again (at most every 15 minutes, Android's own limit), sends what is waiting,
// and goes back to sleep. Nobody has to open the app for the garage owner to see the work.
//
// Two copies of the app may now send the same intent at the same moment (this one and the
// one on screen). That is safe for the same reason a retry is safe: every intent carries its
// Idempotency-Key, and the server answers a repeat with the first answer (Book 1, Chapter 11).
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import '../runtime.dart';

const backgroundSyncTask = 'boda-fix-sync';

/// Runs in its own isolate, with no screens. Must be a top-level function.
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, input) async {
    DartPluginRegistrant.ensureInitialized();
    final rt = await Runtime.open();
    try {
      final me = await rt.tokens.me();
      if (me == null) return true; // nobody signed in: nothing to send
      final memberships = ((jsonDecode(me) as Map)['memberships'] as List?) ?? const [];
      if (memberships.isEmpty) return true;
      rt.api.tenant = (memberships.first as Map)['tenant'] as String?;
      final waiting = await rt.store.outboxSize();
      if (waiting == 0) return true;
      final reached = await rt.sync.drain();
      debugPrint('background sync: $waiting waiting, server reached: $reached');
      return reached; // false asks WorkManager to retry later with its own back-off
    } catch (e) {
      debugPrint('background sync failed: $e');
      return false;
    } finally {
      await rt.close();
    }
  });
}

/// Called once at start-up. "keep": registering again on every launch does not reset the timer.
Future<void> scheduleBackgroundSync() async {
  await Workmanager().initialize(backgroundDispatcher);
  await Workmanager().registerPeriodicTask(
    backgroundSyncTask,
    backgroundSyncTask,
    frequency: const Duration(minutes: 15),
    constraints: Constraints(networkType: NetworkType.connected),
  );
}
