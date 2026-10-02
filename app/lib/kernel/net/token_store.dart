// The phone's sign-in, kept in the Android Keystore through flutter_secure_storage.
// Never in shared preferences, never in logs.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStore {
  TokenStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  String? _access; // kept in memory too: it is read on every request

  Future<String?> access() async => _access ??= await _storage.read(key: 'access');
  Future<String?> refresh() => _storage.read(key: 'refresh');

  Future<void> save({required String access, required String refresh}) async {
    _access = access;
    await _storage.write(key: 'access', value: access);
    await _storage.write(key: 'refresh', value: refresh);
  }

  /// Who signed in, so the app can open offline tomorrow morning.
  Future<String?> me() => _storage.read(key: 'me');
  Future<void> saveMe(String json) => _storage.write(key: 'me', value: json);

  Future<void> clear() async {
    _access = null;
    await _storage.delete(key: 'access');
    await _storage.delete(key: 'refresh');
    await _storage.delete(key: 'me');
  }
}
