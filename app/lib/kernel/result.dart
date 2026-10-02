// Result, borrowed from Rust: every operation returns Ok(value) or Err(failure), and Dart 3
// sealed classes make the compiler check that a caller handled both.
sealed class Result<T> {
  const Result();
}

final class Ok<T> extends Result<T> {
  const Ok(this.value);
  final T value;
}

final class Err<T> extends Result<T> {
  const Err(this.failure);
  final AppFailure failure;
}

/// The error codes the backend exports in the contract, plus four that only happen on a phone.
enum FailureCode {
  notFound, validation, unauthenticated, forbidden, conflict, duplicate, rateLimited,
  limitExceeded, unavailable,
  network, timeout, storage, cancelled, unknown;

  static FailureCode fromServer(String? code) {
    final wanted = (code ?? '').replaceAll('_', '').toLowerCase();
    return values.firstWhere((c) => c.name.toLowerCase() == wanted, orElse: () => unknown);
  }
}

final class AppFailure {
  const AppFailure(this.code, this.message, {this.fields = const {}, this.retryable = false});

  final FailureCode code;
  final String message;
  final Map<String, List<String>> fields;
  final bool retryable;

  @override
  String toString() => 'AppFailure(${code.name}: $message)';
}
