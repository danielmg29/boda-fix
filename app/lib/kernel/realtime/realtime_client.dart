// Live updates: when Wanjiru marks a bike ready at the front desk, Brian's phone in the
// workshop shows it within a second.
//
// The same protocol as the web (Book 1), seen from a phone:
//   1. trade the sign-in for a single-use TICKET, then open the socket with it;
//   2. JOIN one topic per model ("t:otieno-motors:m:job"), with `since` = the last event
//      number we saw, so the server replays what we missed while the phone was asleep;
//   3. an event only says WHICH record changed; we fetch it through the normal list
//      operation, so the same permissions apply. The socket never carries data;
//   4. ping every 25 s. No pong in 10 s means the connection is dead even if Android has
//      not noticed, so we close it and the supervisor reconnects with a growing pause.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../app/env.dart';
import '../concurrency/supervisor.dart';
import '../net/api_client.dart';
import '../result.dart';
import '../store/database.dart';
import '../sync/paging_sync.dart';

enum LiveStatus { off, connecting, live }

class RealtimeClient {
  RealtimeClient(this.api, this.paging, this.store);

  final ApiClient api;
  final PagingSync paging;
  final LocalStore store;

  final status = ValueNotifier<LiveStatus>(LiveStatus.off);

  /// Called when the server says "you missed too much": the model's lists refetch.
  void Function(String model)? onResync;

  final _lastSeq = <String, int>{}; // topic -> last event number seen (memory only)
  final _pending = <String, Set<String>>{}; // model -> ids waiting to be fetched
  Timer? _flush;
  Supervisor? _supervisor;
  WebSocketChannel? _channel;

  static const pingEvery = Duration(seconds: 25);
  static const pongWithin = Duration(seconds: 10);

  /// Start listening to these models for this garage. Calling it again replaces the set.
  void start(String tenant, List<String> models) {
    stop();
    final topics = [for (final m in models) 't:$tenant:m:$m'];
    final supervisor = Supervisor('realtime', (stopped) => _session(topics, stopped));
    _supervisor = supervisor;
    unawaited(supervisor.start());
  }

  void stop() {
    _supervisor?.stop();
    _supervisor = null;
    unawaited(_channel?.sink.close());
    _channel = null;
    _flush?.cancel();
    status.value = LiveStatus.off;
  }

  /// One connection, from ticket to close. Returning (or throwing) lets the supervisor
  /// decide when to try again.
  Future<void> _session(List<String> topics, bool Function() stopped) async {
    status.value = LiveStatus.connecting;
    final ticket = await api.wsTicket();
    if (ticket is! Ok<String>) {
      status.value = LiveStatus.off;
      throw StateError('no ticket: ${(ticket as Err).failure}');
    }
    final channel = WebSocketChannel.connect(Uri.parse('${Env.wsUrl}?ticket=${Uri.encodeQueryComponent(ticket.value)}'));
    _channel = channel;
    await channel.ready.timeout(const Duration(seconds: 10));
    if (stopped()) return;

    var ref = 0;
    void send(Map<String, Object?> m) => channel.sink.add(jsonEncode({...m, 'ref': '${++ref}'}));
    for (final t in topics) {
      send({'op': 'join', 'topic': t, 'since': ?_lastSeq[t]});
    }
    status.value = LiveStatus.live;
    debugPrint('realtime: live on ${topics.length} topics');

    DateTime? waitingSince; // when we sent a ping that has not been answered yet
    final heartbeat = Timer.periodic(pingEvery, (_) {
      if (waitingSince != null && DateTime.now().difference(waitingSince!) > pongWithin) {
        debugPrint('realtime: no pong, closing');
        unawaited(channel.sink.close());
        return;
      }
      waitingSince = DateTime.now();
      send({'op': 'ping'});
    });

    try {
      await for (final raw in channel.stream) {
        if (stopped()) break;
        final msg = (jsonDecode(raw as String) as Map).cast<String, Object?>();
        switch (msg['event']) {
          case 'pong':
            waitingSince = null;
          case 'reply':
            if (msg['status'] != 'ok') debugPrint('realtime: join refused ${msg['topic']}: ${msg['reason']}');
          case 'resync':
            final model = _modelOf(msg['topic'] as String?);
            if (model != null) onResync?.call(model);
          case final String _ when msg['payload'] is Map:
            _onEvent(msg);
        }
      }
    } finally {
      heartbeat.cancel();
      _channel = null;
      if (!stopped()) status.value = LiveStatus.connecting;
    }
    if (!stopped()) throw StateError('socket closed (${channel.closeCode})');
  }

  void _onEvent(Map<String, Object?> msg) {
    final topic = msg['topic'] as String?;
    final model = _modelOf(topic);
    final seq = (msg['seq'] as num?)?.toInt();
    if (topic == null || model == null) return;
    if (seq != null) {
      if (seq <= (_lastSeq[topic] ?? 0)) return; // a replayed event we already applied
      _lastSeq[topic] = seq;
    }
    final payload = (msg['payload']! as Map).cast<String, Object?>();
    final id = payload['id'] as String?;
    if (id == null) return;
    unawaited(_maybeFetch(model, id, (payload['version'] as num?)?.toInt(), created: msg['event'] == 'created'));
  }

  /// Our own change comes back as an event too. If we already hold that version (or newer),
  /// there is nothing to fetch. A record we have never seen is fetched only when it is NEW:
  /// then the lists refetch, because only the server knows where it belongs in each list.
  Future<void> _maybeFetch(String model, String id, int? version, {required bool created}) async {
    final local = await store.readRecord(model, id);
    if (local == null) {
      if (created) onResync?.call(model);
      return;
    }
    final have = (local['version'] as num?)?.toInt();
    if (version != null && have != null && have >= version) return;
    (_pending[model] ??= {}).add(id);
    _flush ??= Timer(const Duration(milliseconds: 300), _fetchPending); // ten events, one request
  }

  Future<void> _fetchPending() async {
    _flush = null;
    final batch = Map.of(_pending);
    _pending.clear();
    for (final e in batch.entries) {
      await paging.fetchIds(e.key, e.value.toList());
    }
  }

  static String? _modelOf(String? topic) {
    final i = topic?.lastIndexOf(':m:') ?? -1;
    return i < 0 ? null : topic!.substring(i + 3);
  }
}
