import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/kodus_api_client.dart';
import '../../core/models/pull_request.dart';

/// Estado de la lista de PRs: carga, datos o error.
typedef PullRequestsState = AsyncValue<List<PullRequest>>;

/// Controlador que carga la lista de PRs desde la API de la instancia.
class PullRequestsController extends StateNotifier<PullRequestsState> {
  PullRequestsController() : super(const AsyncValue<List<PullRequest>>.loading());

  Future<void> load(KodusApiClient? api) async {
    state = const AsyncValue<List<PullRequest>>.loading();
    if (api == null) {
      state = AsyncValue<List<PullRequest>>.error(
        'Sin sesión configurada',
        StackTrace.current,
      );
      return;
    }
    try {
      final prs = await api.fetchPullRequests();
      state = AsyncValue<List<PullRequest>>.data(prs);
    } catch (e, st) {
      state = AsyncValue<List<PullRequest>>.error(e, st);
    }
  }
}

final pullRequestsProvider =
    StateNotifierProvider<PullRequestsController, PullRequestsState>(
      (ref) => PullRequestsController(),
    );

/// Estado de los chips de estadísticas de PRs.
typedef PullRequestStatsState = AsyncValue<PullRequestStats>;

/// Carga los totales + resumen diario para los chips del panel.
class PullRequestStatsController
    extends StateNotifier<PullRequestStatsState> {
  PullRequestStatsController()
    : super(const AsyncValue<PullRequestStats>.loading());

  Future<void> load(KodusApiClient? api) async {
    state = const AsyncValue<PullRequestStats>.loading();
    if (api == null) {
      state = AsyncValue<PullRequestStats>.error(
        'Sin sesión configurada',
        StackTrace.current,
      );
      return;
    }
    try {
      final stats = await api.fetchPullRequestStatsForOrg();
      state = AsyncValue<PullRequestStats>.data(stats);
    } catch (e, st) {
      state = AsyncValue<PullRequestStats>.error(e, st);
    }
  }
}

final pullRequestStatsProvider =
    StateNotifierProvider<PullRequestStatsController, PullRequestStatsState>(
      (ref) => PullRequestStatsController(),
    );
