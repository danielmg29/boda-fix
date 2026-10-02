// Borrowed from Swift actors: tasks for the same key run one at a time, in order.
// Two quick taps on "Save" become two ordered writes, never a race.
import 'dart:async';

class SerialExecutor {
  final _tails = <String, Future<void>>{};

  Future<T> run<T>(String key, Future<T> Function() task) {
    final previous = _tails[key] ?? Future<void>.value();
    final completer = Completer<T>();
    final next = previous.then((_) async {
      try {
        completer.complete(await task());
      } catch (e, s) {
        completer.completeError(e, s);
      }
    });
    _tails[key] = next;
    unawaited(next.whenComplete(() {
      if (identical(_tails[key], next)) _tails.remove(key); // bounded: idle keys are dropped
    }));
    return completer.future;
  }
}
