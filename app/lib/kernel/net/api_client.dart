// The ONE client every model uses. It speaks the generic routes of the backend:
//   GET  /t/<tenant>/<model>/            list (keyset pages)
//   POST /t/<tenant>/<model>/            create   (Idempotency-Key)
//   PATCH /t/<tenant>/<model>/<id>/      update   (If-Match: "<version>")
//   POST /t/<tenant>/<model>/<id>/<cmd>/ command  (If-Match + Idempotency-Key)
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../app/env.dart';
import '../../contract/contract.g.dart' show contractMajor;
import '../contract/meta.dart';
import '../result.dart';
import 'token_store.dart';

/// One page of a list, exactly as the backend sends it.
class Page {
  const Page(this.data, this.next);
  final List<Map<String, Object?>> data;
  final String? next;

  static Page decode(String body) {
    final j = jsonDecode(body) as Map<String, dynamic>;
    return Page([for (final r in j['data'] as List) (r as Map).cast<String, Object?>()], j['next'] as String?);
  }
}

/// What a write looks like on its way to the server (an outbox intent, Chapter 14).
class WriteRequest {
  const WriteRequest({
    required this.id,
    required this.model,
    required this.recordId,
    required this.action,
    required this.payload,
    this.baseVersion,
  });
  final String id; // also the Idempotency-Key
  final String model;
  final String recordId;
  final String action; // create | update | <command>
  final Map<String, Object?> payload;
  final int? baseVersion;
}

class ApiClient {
  ApiClient({required this.tokens, required this.onSignedOut, Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: '${Env.apiUrl}${Contract.current.apiBase}',
              connectTimeout: const Duration(seconds: 8),
              sendTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 15),
              responseType: ResponseType.plain,
              headers: {'Accept-Contract': '$contractMajor'},
            )) {
    _refreshDio = Dio(BaseOptions(baseUrl: _dio.options.baseUrl, responseType: ResponseType.plain,
        connectTimeout: const Duration(seconds: 8)));
    _dio.interceptors.add(_AuthInterceptor(this));
  }

  final TokenStore tokens;
  final void Function() onSignedOut;
  final Dio _dio;
  late final Dio _refreshDio;
  String? tenant; // the garage slug, set by the session

  String get _base => '/t/$tenant';

  // ---------------------------------------------------------------- auth
  Future<Result<Map<String, Object?>>> signIn(String email, String password) =>
      _call(() => _refreshDio.post<String>('/auth/token/', data: {'email': email, 'password': password, 'device': 'android'}),
          _object);

  Future<Result<Map<String, Object?>>> verify(String challenge, String code) =>
      _call(() => _refreshDio.post<String>('/auth/token/verify/', data: {'challenge': challenge, 'code': code, 'device': 'android'}),
          _object);

  Future<Result<Map<String, Object?>>> me() => _call(() => _dio.get<String>('/auth/me/'), _object);

  Future<Result<String>> wsTicket() =>
      _call(() => _dio.post<String>('/auth/ws-ticket/'), (b) => (_object(b))['ticket']! as String);

  Future<void> signOut() async {
    final refresh = await tokens.refresh();
    if (refresh != null) {
      try {
        await _refreshDio.post<String>('/auth/token/revoke/', data: {'refresh': refresh});
      } on DioException catch (_) {/* signing out works offline too */}
    }
    await tokens.clear();
  }

  /// Ten requests that all get 401 at once cause exactly ONE refresh (the interceptor is queued).
  Future<bool> refreshTokens() async {
    final refresh = await tokens.refresh();
    if (refresh == null) return false;
    try {
      final res = await _refreshDio.post<String>('/auth/token/refresh/', data: {'refresh': refresh});
      final j = _object(res.data ?? '{}');
      await tokens.save(access: j['access']! as String, refresh: j['refresh']! as String);
      return true;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) return false;
      rethrow; // offline: keep the tokens, try again later
    }
  }

  // ---------------------------------------------------------------- reads
  Future<Result<Page>> list(String model, Map<String, String> query, {String? after, int? limit, CancelToken? cancel}) =>
      _call(() => _dio.get<String>('$_base/$model/', cancelToken: cancel, queryParameters: {
            ...query,
            'limit': '${limit ?? metaOf(model).defaultPageSize}',
            'after': ?after,
          }), Page.decode);

  Future<Result<Map<String, Object?>>> stats() => _call(() => _dio.get<String>('$_base/stats/'), _object);

  // ---------------------------------------------------------------- writes
  Future<Result<Map<String, Object?>>> send(WriteRequest w) {
    final base = '$_base/${w.model}/';
    final opts = Options(headers: {
      'Idempotency-Key': w.id,
      if (w.baseVersion != null) 'If-Match': '"${w.baseVersion}"',
    });
    return _call(() => switch (w.action) {
          'create' => _dio.post<String>(base, data: w.payload, options: opts),
          'update' => _dio.patch<String>('$base${w.recordId}/', data: w.payload, options: opts),
          final command => _dio.post<String>('$base${w.recordId}/$command/', data: w.payload, options: opts),
        }, _object);
  }

  Future<Result<Map<String, Object?>>> upload(String key, List<int> bytes, String filename) => _call(
      () => _dio.post<String>('$_base/uploads/',
          data: FormData.fromMap({'key': key, 'file': MultipartFile.fromBytes(bytes, filename: filename)})),
      _object);

  // ---------------------------------------------------------------- plumbing
  Future<Result<T>> _call<T>(Future<Response<String>> Function() run, FutureOr<T> Function(String) decode) async {
    try {
      final res = await run();
      return Ok(await decode(res.data ?? '{}'));
    } on DioException catch (e) {
      return Err(failureFrom(e));
    } on FormatException catch (e) {
      return Err(AppFailure(FailureCode.unknown, 'The server sent something unexpected. ($e)'));
    }
  }

  static Map<String, Object?> _object(String body) => (jsonDecode(body) as Map).cast<String, Object?>();
}

/// Turns any Dio error into an AppFailure with a code, a message and field errors.
AppFailure failureFrom(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout || DioExceptionType.sendTimeout || DioExceptionType.receiveTimeout:
      return const AppFailure(FailureCode.timeout, 'The network is slow. Your work is saved; we will try again.',
          retryable: true);
    case DioExceptionType.connectionError || DioExceptionType.unknown when e.response == null:
      return const AppFailure(FailureCode.network, 'No network. Your work is saved on this phone.', retryable: true);
    case DioExceptionType.cancel:
      return const AppFailure(FailureCode.cancelled, 'Cancelled.');
    default:
      break;
  }
  final status = e.response?.statusCode ?? 0;
  Map<String, Object?> body = const {};
  try {
    body = (jsonDecode(e.response?.data?.toString() ?? '{}') as Map).cast<String, Object?>();
  } on FormatException catch (_) {
    debugPrint('non-JSON error body ($status)');
  }
  final code = status == 426 ? FailureCode.unavailable : FailureCode.fromServer(body['code'] as String?);
  final fields = ((body['fields'] as Map?) ?? const {})
      .map((k, v) => MapEntry(k.toString(), (v as List).map((m) => m.toString()).toList()));
  final message = (body['detail'] as String?) ??
      Contract.current.errors[body['code']] ??
      (status == 426 ? 'Please update Boda Fix.' : 'Something went wrong ($status).');
  return AppFailure(code, message, fields: fields, retryable: body['retryable'] == true || status >= 500);
}

class _AuthInterceptor extends QueuedInterceptor {
  _AuthInterceptor(this.api);
  final ApiClient api;

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final access = await api.tokens.access();
    if (access != null) options.headers['Authorization'] = 'Bearer $access';
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    if (err.response?.statusCode != 401 || err.requestOptions.extra['retried'] == true) {
      return handler.next(err);
    }
    bool refreshed;
    try {
      refreshed = await api.refreshTokens();
    } on DioException catch (_) {
      return handler.next(err); // offline while refreshing: report the original error
    }
    if (!refreshed) {
      await api.tokens.clear();
      api.onSignedOut();
      return handler.next(err);
    }
    final retry = err.requestOptions
      ..extra['retried'] = true
      ..headers['Authorization'] = 'Bearer ${await api.tokens.access()}';
    try {
      handler.resolve(await api._refreshDio.fetch<String>(retry));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}
