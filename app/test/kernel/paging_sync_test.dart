// PagingSync must always FINISH. A bug once made a refresh wait for itself forever: the
// rows were saved and shown, but the spinner never stopped (see Chapter 15).
import 'package:boda_fix/kernel/net/api_client.dart';
import 'package:boda_fix/kernel/result.dart';
import 'package:boda_fix/kernel/store/database.dart';
import 'package:boda_fix/kernel/sync/paging_sync.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_test/flutter_test.dart';

class _Api implements ApiClient {
  int calls = 0;

  @override
  Future<Result<Page>> list(String model, Map<String, String> query, {String? after, int? limit, CancelToken? cancel}) async {
    calls++;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return const Ok(Page([{'id': 'j1', 'version': 1}], null));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Store implements LocalStore {
  @override
  Future<void> replaceWindow(String model, String query, List<Map<String, Object?>> rows, String? cursor) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('a refresh finishes, and two at once cost one request', () async {
    final api = _Api();
    final paging = PagingSync(api, _Store());
    final both = await Future.wait([paging.refresh('job', ''), paging.refresh('job', '')])
        .timeout(const Duration(seconds: 2));
    expect(both.every((r) => r is Ok), isTrue);
    expect(api.calls, 1);
    // The key was released: the next refresh asks the server again.
    await paging.refresh('job', '').timeout(const Duration(seconds: 2));
    expect(api.calls, 2);
  });
}
