import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/storage/session_controller.dart';
import '../features/cockpit/cockpit_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/prs/pull_requests_screen.dart';
import '../features/settings/settings_screen.dart';
import 'home_shell.dart';

/// Rutas de la app.
///
/// - `/onboarding`: configuración de la instancia self-hosted (URL + token).
/// - `/` (shell): Cockpit, Pull Requests y Ajustes.
final routerProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(sessionProvider);

  return GoRouter(
    initialLocation: session.isAuthenticated ? '/' : '/onboarding',
    redirect: (context, state) {
      final authenticated = ref.read(sessionProvider).isAuthenticated;
      final goingToOnboarding = state.matchedLocation == '/onboarding';
      if (!authenticated && !goingToOnboarding) return '/onboarding';
      if (authenticated && goingToOnboarding) return '/';
      return null;
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => HomeShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/', builder: (context, state) => const CockpitScreen()),
          GoRoute(
            path: '/pull-requests',
            builder: (context, state) => const PullRequestsScreen(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsScreen(),
          ),
        ],
      ),
    ],
  );
});
