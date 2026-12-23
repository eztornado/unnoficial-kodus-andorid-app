import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/cockpit_validation.dart';
import '../models/issue.dart';
import '../models/organization.dart';
import '../models/pull_request.dart';
import '../models/security_scan.dart';
import '../models/usage_overview.dart';
import '../storage/session_controller.dart';

/// Nombre de la organización de la instancia (cabecera del shell y Cockpit).
final organizationNameProvider = FutureProvider<String?>((ref) async {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return api.fetchOrganizationName();
});

/// Equipos de la organización.
final teamsProvider = FutureProvider<List<Team>>((ref) async {
  final api = ref.watch(apiClientProvider);
  if (api == null) return const [];
  return api.fetchTeams();
});

/// Repositorios seleccionados de un equipo.
final teamRepositoriesProvider =
    FutureProvider.family<List<CodeRepository>, String>((ref, teamId) async {
      final api = ref.watch(apiClientProvider);
      if (api == null) return const [];
      return api.fetchSelectedRepositories(teamId);
    });

/// Repositorios del primer equipo activo (para selectores y resúmenes).
final repositoriesProvider = FutureProvider<List<CodeRepository>>((ref) async {
  final teams = await ref.watch(teamsProvider.future);
  final valid = teams.where((t) => t.id.isNotEmpty && t.id != 'unknown');
  if (valid.isEmpty) return const [];
  return ref.watch(teamRepositoriesProvider(valid.first.id).future);
});

/// Validación de datos del cockpit.
final cockpitValidationProvider = FutureProvider<CockpitValidation?>((
  ref,
) async {
  final session = ref.watch(sessionProvider);
  final api = ref.watch(apiClientProvider);
  final orgId = session.organizationId;
  if (api == null || orgId == null) return null;
  return api.fetchCockpitValidation(organizationId: orgId);
});

/// Estadísticas de reviews (totales + pulso diario).
final reviewStatsProvider = FutureProvider<PullRequestStats>((ref) async {
  final api = ref.watch(apiClientProvider);
  if (api == null) return const PullRequestStats();
  return api.fetchPullRequestStatsForOrg();
});

/// Consumo de tokens de los últimos [days] días.
final usageOverviewProvider = FutureProvider.family<UsageOverview?, int>((
  ref,
  days,
) async {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  final now = DateTime.now().toUtc();
  final start = now.subtract(Duration(days: days));
  String fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
  return api.fetchUsageOverview(startDate: fmt(start), endDate: fmt(now));
});

/// Issues detectados por Kody.
final issuesProvider = FutureProvider<List<Issue>>((ref) async {
  final api = ref.watch(apiClientProvider);
  if (api == null) return const [];
  return api.fetchIssues();
});

/// Escaneos profundos de seguridad.
final securityScansProvider = FutureProvider<List<SecurityScan>>((ref) async {
  final api = ref.watch(apiClientProvider);
  if (api == null) return const [];
  return api.fetchSecurityScans();
});
