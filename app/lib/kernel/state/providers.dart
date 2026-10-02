// The providers every projected screen uses. All of them are generic: the model name is
// an argument, never a type.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../result.dart';
import '../runtime.dart';
import '../session/session.dart';

/// Created in main() and handed to ProviderScope. Lives as long as the app.
final runtimeProvider = Provider<Runtime>((ref) => throw StateError('runtimeProvider must be overridden in main()'));

final sessionProvider = NotifierProvider<SessionNotifier, SessionState>(SessionNotifier.new);

/// Is the phone online? Mirrors Runtime.network for widgets.
final onlineProvider = StreamProvider<bool>((ref) {
  final net = ref.watch(runtimeProvider).network;
  final controller = StreamController<bool>();
  void push() => controller.add(net.value);
  net.addListener(push);
  push();
  ref.onDispose(() {
    net.removeListener(push);
    unawaited(controller.close());
  });
  return controller.stream;
});

final pendingCountProvider = StreamProvider<int>((ref) => ref.watch(runtimeProvider).store.watchPendingCount());

typedef ListArgs = ({String model, String query});

enum ListStatus { loading, ready, failed }

@immutable
class ListState {
  const ListState({this.ids = const [], this.status = ListStatus.loading, this.failure, this.refreshing = false});

  final List<String> ids;
  final ListStatus status;
  final AppFailure? failure;
  final bool refreshing;

  ListState copyWith({List<String>? ids, ListStatus? status, AppFailure? failure, bool? refreshing}) => ListState(
      ids: ids ?? this.ids,
      status: status ?? this.status,
      failure: failure ?? this.failure,
      refreshing: refreshing ?? this.refreshing);
}

/// A list on screen = an ID window in the local store, watched for its lifetime.
/// The network fills the store; the store fills the screen.
class RecordListNotifier extends Notifier<ListState> {
  RecordListNotifier(this.args);
  final ListArgs args;

  @override
  ListState build() {
    final rt = ref.watch(runtimeProvider);
    final sub = rt.store.watchIds(args.model, args.query).listen((ids) {
      state = state.copyWith(ids: ids, status: ids.isEmpty && state.status == ListStatus.loading ? null : ListStatus.ready);
    });
    ref.onDispose(sub.cancel); // the destructor, registered at creation
    unawaited(Future.microtask(refresh));
    return const ListState();
  }

  Future<void> refresh() async {
    final rt = ref.read(runtimeProvider);
    if (!ref.mounted) return;
    state = state.copyWith(refreshing: true);
    debugPrint('list refresh ${args.model}?${args.query}: start');
    final Result<void> result;
    try {
      // Bounded: whatever happens below, the spinner stops within 30 seconds.
      result = await rt.paging.refresh(args.model, args.query).timeout(const Duration(seconds: 30),
          onTimeout: () => const Err(AppFailure(FailureCode.timeout, 'The list took too long to update.')));
    } catch (e, stack) {
      // A bug, not a network problem: say so loudly in the log, and never leave the
      // spinner turning forever.
      debugPrint('list refresh ${args.model}?${args.query} crashed: $e\n$stack');
      if (ref.mounted) {
        state = state.copyWith(
            refreshing: false, failure: AppFailure(FailureCode.storage, 'Could not update this list. ($e)'));
      }
      return;
    }
    if (!ref.mounted) {
      debugPrint('list refresh ${args.model}?${args.query} finished after its screen closed');
      return;
    }
    debugPrint('list refresh ${args.model}?${args.query}: ${result is Ok ? 'ok' : (result as Err).failure}');
    state = switch (result) {
      Ok() => state.copyWith(status: ListStatus.ready, refreshing: false),
      Err(:final failure) => state.copyWith(
          // Offline with rows on the phone is still "ready": we show what we have.
          status: state.ids.isEmpty ? ListStatus.failed : ListStatus.ready,
          failure: failure,
          refreshing: false),
    };
  }

  Future<void> loadMore() => ref.read(runtimeProvider).paging.loadMore(args.model, args.query);
}

final recordListProvider = NotifierProvider.autoDispose.family<RecordListNotifier, ListState, ListArgs>(
    RecordListNotifier.new,
    retry: (_, _) => null); // retrying belongs to the sync layer, which knows about the network

typedef RecordKey = ({String model, String id});

/// One record as a stream. A row watches exactly one of these.
final recordProvider = StreamProvider.autoDispose.family<Map<String, Object?>?, RecordKey>(
    (ref, key) => ref.watch(runtimeProvider).store.watchRecord(key.model, key.id),
    retry: (_, _) => null);

/// Records that point at a parent: the parts used on one job.
typedef ChildrenKey = ({String model, String field, String parentId});

final childrenProvider = StreamProvider.autoDispose.family<List<Map<String, Object?>>, ChildrenKey>((ref, key) {
  final rt = ref.watch(runtimeProvider);
  unawaited(rt.paging.refresh(key.model, '${key.field}=${key.parentId}'));
  return rt.store.watchWhere(key.model, key.field, key.parentId);
}, retry: (_, _) => null);

/// Dashboard numbers. Online only: they are about "now".
final statsProvider = FutureProvider.autoDispose<Result<Map<String, Object?>>>(
    (ref) => ref.watch(runtimeProvider).api.stats(),
    retry: (_, _) => null);
