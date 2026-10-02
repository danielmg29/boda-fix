// The local store, on a real SQLite database in memory. These tests guard the promise
// every screen relies on: when the store changes, whoever is watching hears about it.
import 'package:boda_fix/kernel/store/database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late LocalStore store;
  setUp(() => store = LocalStore.forTesting(NativeDatabase.memory()));
  tearDown(() => store.close());

  test('a screen already watching a job sees the newer version arrive', () async {
    await store.upsertServer('job', {'id': 'j1', 'version': 1, 'status': 'received'});
    final seen = <Object?>[];
    final sub = store.watchRecord('job', 'j1').listen((r) => seen.add(r?['status']));
    await pumpEventQueue();
    await store.upsertServer('job', {'id': 'j1', 'version': 2, 'status': 'diagnosing'});
    await pumpEventQueue();
    expect(seen, ['received', 'diagnosing']);
    await sub.cancel();
  });

  test('an older version never replaces a newer one', () async {
    await store.upsertServer('job', {'id': 'j1', 'version': 3, 'status': 'fixing'});
    await store.upsertServer('job', {'id': 'j1', 'version': 2, 'status': 'diagnosing'});
    expect((await store.readRecord('job', 'j1'))?['status'], 'fixing');
  });

  test('parts used appear under their job while the job is open', () async {
    final seen = <int>[];
    final sub = store.watchWhere('jobpart', 'job', 'j1').listen((rows) => seen.add(rows.length));
    await pumpEventQueue();
    await store.replaceWindow('jobpart', 'job=j1', [
      {'id': 'p1', 'job': {'id': 'j1', 'display': 'KMFB 482L'}, 'quantity': 1},
      {'id': 'p2', 'job': {'id': 'j1', 'display': 'KMFB 482L'}, 'quantity': 2},
    ], null);
    await pumpEventQueue();
    expect(seen.last, 2);
    await sub.cancel();
  });
}
