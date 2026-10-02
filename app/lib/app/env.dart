// Values that differ between builds come from --dart-define, never from source code.
//   flutter run --dart-define=API_URL=http://10.0.2.2:8000
class Env {
  Env._();

  /// 10.0.2.2 is how the Android emulator reaches the computer it runs on.
  static const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8000');

  static String get wsUrl => '${apiUrl.replaceFirst(RegExp('^http'), 'ws')}/ws/';

  /// Development builds show the demo garage's accounts on the sign-in screen.
  static const demo = bool.fromEnvironment('DEMO');

  static const demoPassword = 'boda-demo-2026';
}
