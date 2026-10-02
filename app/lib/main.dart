// Start-up, in the order the kernel needs it:
//   1. open the runtime (database, tokens, HTTP client, outbox, sync loop) ONCE;
//   2. let features register their blocks and screens;
//   3. hand the runtime to Riverpod and start the app;
//   4. start the background rhythm (sync now, every 20 s, and when the network returns).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/router.dart';
import 'features/garage/parts_used.dart';
import 'gallery/gallery_screen.dart';
import 'kernel/runtime.dart';
import 'kernel/state/providers.dart';
import 'kernel/sync/background.dart';
import 'theme/theme.dart';
import 'theme/tokens.g.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (const bool.fromEnvironment('GALLERY')) {
    runApp(const _Themed(child: GalleryScreen(offline: bool.fromEnvironment('GALLERY_OFFLINE'))));
    return;
  }
  final runtime = await Runtime.open();
  registerGarage();
  runApp(ProviderScope(
    overrides: [runtimeProvider.overrideWithValue(runtime)],
    child: const BodaFixApp(),
  ));
  runtime.start();
  try {
    await scheduleBackgroundSync();
  } catch (e) {
    debugPrint('background sync not scheduled: $e'); // the app works without it
  }
  // The screenshot scripts wait for this line in the device log before they look.
  WidgetsBinding.instance.addPostFrameCallback((_) => debugPrint('BODA_READY'));
}

class BodaFixApp extends ConsumerWidget {
  const BodaFixApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Boda Fix',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(AcTokens.light, dark: false),
      darkTheme: buildTheme(AcTokens.dark, dark: true),
      themeMode: ThemeMode.system,
      routerConfig: ref.watch(routerProvider),
    );
  }
}

class _Themed extends StatelessWidget {
  const _Themed({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(AcTokens.light, dark: false),
        darkTheme: buildTheme(AcTokens.dark, dark: true),
        home: child,
      );
}
