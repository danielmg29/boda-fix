// The runtime kernel: the services every screen shares, created once at start-up and
// released once at the end. No screen opens its own database, socket or HTTP client.
import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import 'concurrency/serial_executor.dart';
import 'net/api_client.dart';
import 'net/token_store.dart';
import 'realtime/realtime_client.dart';
import 'store/database.dart';
import 'sync/outbox.dart';
import 'sync/paging_sync.dart';
import 'sync/sync_loop.dart';

class Runtime {
  Runtime._(this.store, this.tokens, this.api, this.outbox, this.sync, this.paging, this.network)
      : realtime = RealtimeClient(api, paging, store) {
    // "You missed too much": every list of that model on this phone refetches.
    realtime.onResync = (model) async {
      for (final q in await store.windowQueries(model)) {
        unawaited(paging.refresh(model, q));
      }
    };
  }

  final LocalStore store;
  final TokenStore tokens;
  final ApiClient api;
  final Outbox outbox;
  final SyncLoop sync;
  final PagingSync paging;
  final NetworkStatus network;
  final RealtimeClient realtime;
  final signedOut = ValueNotifier<int>(0); // bumps when the server says "sign in again"
  Timer? _tick;
  Timer? _debounce;
  StreamSubscription<List<ConnectivityResult>>? _conn;

  static Future<Runtime> open({LocalStore? store, TokenStore? tokens}) async {
    final s = store ?? LocalStore();
    final t = tokens ?? TokenStore();
    late final Runtime rt;
    final api = ApiClient(tokens: t, onSignedOut: () => rt.signedOut.value++);
    final executor = SerialExecutor();
    final outbox = Outbox(s, executor, kick: () => rt.kick());
    rt = Runtime._(s, t, api, outbox, SyncLoop(s, api), PagingSync(api, s), NetworkStatus());
    return rt;
  }

  /// Start the background rhythm: try to sync now, every 20 seconds, and whenever the
  /// network comes back.
  void start() {
    _conn = Connectivity().onConnectivityChanged.listen((r) {
      final online = r.any((c) => c != ConnectivityResult.none);
      network.value = online;
      if (online) kick();
    });
    _tick = Timer.periodic(const Duration(seconds: 20), (_) => kick());
    kick();
  }

  /// "Try to send now." Debounced, so ten quick saves cause one sync pass.
  void kick() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      final reachedServer = await sync.drain();
      if (!reachedServer) network.value = false;
    });
  }

  /// Signed in: listen live to every model this person may list.
  void goLive(String tenant, List<String> models) => realtime.start(tenant, models);

  Future<void> close() async {
    realtime.stop();
    _tick?.cancel();
    _debounce?.cancel();
    await _conn?.cancel();
    await store.close();
  }
}

/// true while the phone believes it can reach the server.
class NetworkStatus extends ValueNotifier<bool> {
  NetworkStatus() : super(true);
}
