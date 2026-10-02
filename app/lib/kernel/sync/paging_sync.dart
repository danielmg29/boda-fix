// Borrowed from Android's Paging 3 RemoteMediator: the UI only ever reads the local store,
// and this class fills the store from the network, one keyset page at a time.
import 'package:flutter/foundation.dart';

import '../contract/meta.dart';
import '../net/api_client.dart';
import '../result.dart';
import '../store/database.dart';
import 'query.dart';

class PagingSync {
  PagingSync(this.api, this.store);

  final ApiClient api;
  final LocalStore store;
  final _inFlight = <String, Future<Result<void>>>{};

  Future<Result<void>> refresh(String model, String query) => _once('$model?$query#refresh', () async {
        debugPrint('sync $model?$query: asking the server');
        final page = await api.list(model, parseQuery(query));
        debugPrint('sync $model?$query: server answered ${page is Ok ? 'ok' : 'error'}');
        switch (page) {
          case Ok(:final value):
            await store.replaceWindow(model, query, value.data, value.next);
            debugPrint('sync $model?$query: saved ${value.data.length} rows');
            return const Ok(null);
          case Err(:final failure):
            return Err(failure);
        }
      });

  Future<Result<void>> loadMore(String model, String query) => _once('$model?$query#more', () async {
        final cursor = await store.cursorFor(model, query);
        if (cursor == null) return const Ok(null); // the end of the list
        final page = await api.list(model, parseQuery(query), after: cursor);
        switch (page) {
          case Ok(:final value):
            await store.appendWindow(model, query, value.data, value.next);
            return const Ok(null);
          case Err(:final failure):
            return Err(failure);
        }
      });

  /// Real-time events say WHICH records changed; this fetches them through the normal list
  /// operation, so the same permissions apply.
  Future<void> fetchIds(String model, List<String> ids) async {
    if (ids.isEmpty) return;
    final page = await api.list(model, {'id__in': ids.join(',')}, limit: metaOf(model).maxPageSize);
    if (page case Ok(:final value)) {
      for (final r in value.data) {
        await store.upsertServer(model, r);
      }
    }
  }

  /// Coalesce: two scroll events at the bottom of a list cause one request.
  Future<Result<void>> _once(String key, Future<Result<void>> Function() task) =>
      // A block body, not `=> _inFlight.remove(key)`: remove() RETURNS the removed value,
      // which is this very future, and whenComplete waits for a returned future. The
      // arrow version waits for itself forever (Chapter 15 tells the story).
      _inFlight[key] ??= _guard(key, task).whenComplete(() {
        _inFlight.remove(key);
      });

  /// A crash inside a sync step becomes an Err with the reason in the log, so one bad row
  /// can never leave a list spinning (and a coalesced key stuck) for the rest of the session.
  static Future<Result<void>> _guard(String key, Future<Result<void>> Function() task) async {
    try {
      return await task();
    } catch (e, stack) {
      debugPrint('sync $key failed: $e\n$stack');
      return Err(AppFailure(FailureCode.storage, 'Could not save what the server sent. ($e)'));
    }
  }
}
