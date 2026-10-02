// Every screen has an address, like the web (Book 1): /today, /m/job, /m/job/<id>.
// The router also guards the door: no session, no screens.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../kernel/contract/meta.dart';
import '../kernel/session/session.dart';
import '../kernel/state/providers.dart';
import '../kernel/ui/overrides.dart';
import '../kernel/ui/screens/detail_screen.dart';
import '../kernel/ui/screens/form_screen.dart';
import '../kernel/ui/screens/list_screen.dart';
import '../kernel/ui/screens/today_screen.dart';
import '../kernel/ui/slots.dart';
import '../kernel/ui/textures.dart';
import 'env.dart';
import 'shell.dart';
import 'sign_in_screen.dart';

final _root = GlobalKey<NavigatorState>(debugLabel: 'root');

final routerProvider = Provider<GoRouter>((ref) {
  // go_router asks "where should this go?" again whenever the session changes.
  final changed = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => changed.value++);
  ref.onDispose(changed.dispose);

  String home() {
    final d = destinationsFor(ref.read(sessionProvider));
    return d.isEmpty ? '/signin' : d.first.path;
  }

  final router = GoRouter(
    navigatorKey: _root,
    initialLocation: '/start',
    refreshListenable: changed,
    redirect: (context, state) {
      final session = ref.read(sessionProvider);
      final at = state.matchedLocation;
      return switch (session) {
        SessionStarting() => at == '/start' ? null : '/start',
        SignedIn() when at == '/start' || at == '/signin' || at == '/demo-login' => home(),
        SignedIn() => null,
        _ when at == '/demo-login' && Env.demo => null,
        _ => at == '/signin' ? null : '/signin',
      };
    },
    routes: [
      GoRoute(path: '/start', builder: (_, _) => const _Starting()),
      GoRoute(path: '/signin', builder: (_, _) => const SignInScreen()),
      // Development builds only: bodafix://app/demo-login?as=brian@bodafix.test signs in as a
      // demo account. The screenshot scripts use it; a release build ignores it.
      GoRoute(
        path: '/demo-login',
        builder: (_, state) => SignInScreen(demoAccount: state.uri.queryParameters['as']),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/today', builder: (_, _) => const TodayScreen()),
          GoRoute(
            path: '/m/:model',
            redirect: (_, state) => Contract.current.models.containsKey(state.pathParameters['model']) ? null : '/today',
            builder: (context, state) {
              final model = state.pathParameters['model']!;
              final custom = Overrides.screenFor(model, 'list');
              if (custom != null) return custom(context, null);
              final badge = Slots.of(metaOf(model)).badge;
              return ListScreen(
                key: ValueKey('list-$model'),
                modelKey: model,
                initialFilter: badge == null ? null : state.uri.queryParameters[badge.name],
              );
            },
            routes: [
              GoRoute(
                path: 'new',
                parentNavigatorKey: _root,
                builder: (context, state) {
                  final model = state.pathParameters['model']!;
                  final custom = Overrides.screenFor(model, 'form');
                  if (custom != null) return custom(context, null);
                  final fields = metaOf(model).fields.map((f) => f.name).toSet();
                  return FormScreen(
                    modelKey: model,
                    preset: {
                      for (final e in state.uri.queryParameters.entries)
                        if (fields.contains(e.key)) e.key: e.value,
                    },
                  );
                },
              ),
              GoRoute(
                path: ':id',
                parentNavigatorKey: _root,
                builder: (context, state) {
                  final model = state.pathParameters['model']!;
                  final id = state.pathParameters['id']!;
                  final custom = Overrides.screenFor(model, 'detail');
                  return custom != null ? custom(context, id) : DetailScreen(modelKey: model, id: id);
                },
                routes: [
                  GoRoute(
                    path: 'edit',
                    parentNavigatorKey: _root,
                    builder: (context, state) =>
                        FormScreen(modelKey: state.pathParameters['model']!, id: state.pathParameters['id']),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// The half second while the phone reads its saved session.
class _Starting extends StatelessWidget {
  const _Starting();

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: CheckerPlate(child: Center(child: CircularProgressIndicator(color: Colors.white))),
      );
}
