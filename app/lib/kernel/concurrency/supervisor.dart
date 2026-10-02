// Borrowed from Elixir supervisors: a loop that restarts itself with growing, jittered
// pauses when it crashes, and starts counting again after a healthy minute.
import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

class Supervisor {
  Supervisor(this.name, this.body, {this.maxDelay = const Duration(seconds: 30)});

  final String name;
  final Future<void> Function(bool Function() isStopped) body;
  final Duration maxDelay;
  bool _stopped = false;
  final _rand = Random();

  Future<void> start() async {
    var attempt = 0;
    while (!_stopped) {
      final began = DateTime.now();
      try {
        await body(() => _stopped);
      } catch (e) {
        debugPrint('[$name] stopped with $e');
      }
      if (_stopped) break;
      if (DateTime.now().difference(began) > const Duration(minutes: 1)) attempt = 0;
      final ms = min(maxDelay.inMilliseconds, 500 * pow(2, attempt++).toInt());
      await Future<void>.delayed(Duration(milliseconds: (ms * (0.5 + _rand.nextDouble())).round()));
    }
  }

  void stop() => _stopped = true;
}
