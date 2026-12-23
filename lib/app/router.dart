import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/storage/session_controller.dart';
import '../features/byok/byok_screen.dart';
import '../features/cockpit/cockpit_screen.dart';
import '../features/deepscan/deep_scan_screen.dart';
import '../features/issues/issues_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/organization/organization_screen.dart';
import '../features/prs/pull_request_detail_screen.dart';
import '../features/prs/pull_requests_screen.dart';
import '../features/rules/rules_screen.dart';
import '../features/settings/review_settings_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/usage/token_usage_screen.dart';
import 'home_shell.dart';

/// Rutas de la app, alineadas con la navegación del panel web:
///
/// - `/reviews` — Reviews (antes PRs), detalle en `/reviews/detail`.
/// - `/` — Cockpit.
/// - `/deep-scan` — Deep scan.
/// - `/organization` — Repositorios de la organización.
/// - `/byok` — AI providers (BYOK).
/// - `/review-settings`, `/rules`, `/issues` — Code review.
/// - `/usage`, `/settings` — Organización y ajustes.
///
/// `/pull-requests` redirige a `/reviews`; `/pull-requests/detail` se mantiene
/// como alias para deep-links de notificaciones ya emitidas.
final routerProvider = Provider<GoRouter>((ref) {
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
      ShellRoute(
        builder: (context, state, child) =>
            HomeShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/', builder: (context, state) => const CockpitScreen()),
          GoRoute(
            path: '/reviews',
            builder: (context, state) => const PullRequestsScreen(),
          ),
          GoRoute(
            path: '/reviews/detail',
            builder: (context, state) => PullRequestDetailScreen(
              ref: PullRequestRef.fromQuery(state.uri.queryParameters),
            ),
          ),
          GoRoute(
            path: '/pull-requests',
            redirect: (context, state) => '/reviews',
          ),
          GoRoute(
            path: '/pull-requests/detail',
            builder: (context, state) => PullRequestDetailScreen(
              ref: PullRequestRef.fromQuery(state.uri.queryParameters),
            ),
          ),
          GoRoute(
            path: '/deep-scan',
            builder: (context, state) => const DeepScanScreen(),
          ),
          GoRoute(
            path: '/organization',
            builder: (context, state) => const OrganizationScreen(),
          ),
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
            path: '/issues',
            builder: (context, state) => const IssuesScreen(),
          ),
          GoRoute(
            path: '/usage',
            builder: (context, state) => const TokenUsageScreen(),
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
