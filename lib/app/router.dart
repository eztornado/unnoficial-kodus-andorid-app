import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/storage/session_controller.dart';
import '../features/byok/byok_screen.dart';
import '../features/cockpit/cockpit_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/organization/organization_screen.dart';
import '../features/prs/pull_request_detail_screen.dart';
import '../features/prs/pull_requests_screen.dart';
import '../features/rules/rules_screen.dart';
import '../features/settings/review_settings_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/usage/token_usage_screen.dart';
import 'home_shell.dart';

/// Rutas de la app.
///
/// - `/onboarding`: configuración de la instancia self-hosted (URL + token).
/// - `/` (shell): Cockpit, Pull Requests y Ajustes.
final routerProvider = Provider<GoRouter>((ref) {
  // El GoRouter se crea una sola vez; la sesión se lee dentro del redirect
  // con `ref.read` para no reconstruir el router (y perder el estado de
  // navegación) en cada signIn/signOut. La sesión ya está restaurada en
  // `main()` antes del primer frame.
  final initialSession = ref.read(sessionProvider);

  return GoRouter(
    initialLocation: initialSession.isAuthenticated ? '/' : '/onboarding',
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
      // Subpantallas fuera del shell (sin barra de navegación inferior).
      GoRoute(
        path: '/byok',
        builder: (context, state) => const ByokScreen(),
      ),
      GoRoute(
        path: '/review-settings',
        builder: (context, state) => const ReviewSettingsScreen(),
      ),
      GoRoute(
        path: '/rules',
        builder: (context, state) => const RulesScreen(),
      ),
      GoRoute(
        path: '/organization',
        builder: (context, state) => const OrganizationScreen(),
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
            path: '/pull-requests/detail',
            builder: (context, state) => PullRequestDetailScreen(
              ref: PullRequestRef.fromQuery(
                state.uri.queryParameters,
              ),
            ),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsScreen(),
          ),
          GoRoute(
            path: '/usage',
            builder: (context, state) => const TokenUsageScreen(),
          ),
        ],
      ),
    ],
  );
});
