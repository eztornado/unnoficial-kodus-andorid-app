import '../core/models/pull_request.dart';

/// Tipo de cambio detectado en un Pull Request vigilado.
enum PRChangeType { newPR, stateChanged, reviewStatusChanged }

/// Un cambio detectado sobre un PR: entrada nueva o cambio de estado.
class PRChange {
  const PRChange({
    required this.type,
    required this.pr,
    this.previousState,
    this.previousRunStatus,
  });

  final PRChangeType type;
  final PullRequest pr;

  /// Estado anterior cuando [type] es [PRChangeType.stateChanged].
  final String? previousState;

  /// Estado de revisión anterior cuando [type] es
  /// [PRChangeType.reviewStatusChanged].
  final String? previousRunStatus;

  /// Título legible para notificaciones.
  String get title {
    final n = pr.number ?? 0;
    switch (type) {
      case PRChangeType.newPR:
        return 'Nuevo PR #$n en ${pr.repository}';
      case PRChangeType.stateChanged:
        return 'PR #$n (${pr.repository}): ${previousState ?? '?'} → '
            '${pr.state}';
      case PRChangeType.reviewStatusChanged:
        final newStatus = (pr.runStatus ?? '').toLowerCase();
        if (newStatus.contains('success') ||
            newStatus.contains('completed')) {
          return '✅ Kody terminó la revisión de PR #$n';
        }
        if (newStatus.contains('progress') ||
            newStatus.contains('executing') ||
            newStatus.contains('running')) {
          return '🔄 Kody está revisando el PR #$n';
        }
        if (newStatus.contains('error') || newStatus.contains('fail')) {
          return '⚠️ Error en la revisión de PR #$n (${pr.repository})';
        }
        return 'PR #$n (${pr.repository}): revisión '
            '${previousRunStatus ?? '?'} → ${pr.runStatus}';
    }
  }
}

/// Compara la lista actual de PRs con el snapshot anterior y devuelve los
/// cambios (nuevos PRs y cambios de estado), ignorando repos silenciados.
///
/// [previousRunStatuses] permite detectar además los cambios del estado de
/// revisión de Kody ("En progreso" → "Success" → notificación). Solo se
/// emiten para PRs ya conocidos y cuando había un estado previo registrado,
/// para no generar tormenta de notificaciones en el primer sondeo.
List<PRChange> detectChanges(
  List<PullRequest> current,
  Map<String, String> previousStates, {
  Set<String> mutedRepos = const {},
  Set<String> mutedIds = const {},
  Map<String, String> previousRunStatuses = const {},
}) {
  final changes = <PRChange>[];
  for (final pr in current) {
    if (mutedIds.contains(pr.id)) continue;
    if (pr.repository.isNotEmpty && mutedRepos.contains(pr.repository)) {
      continue;
    }
    final previous = previousStates[pr.id];
    if (previous == null) {
      changes.add(PRChange(type: PRChangeType.newPR, pr: pr));
      continue;
    }
    if (previous != pr.state) {
      changes.add(
        PRChange(
          type: PRChangeType.stateChanged,
          pr: pr,
          previousState: previous,
        ),
      );
    }
    final runStatus = pr.runStatus;
    final previousRun = previousRunStatuses[pr.id];
    if (previousRun != null &&
        runStatus != null &&
        runStatus.isNotEmpty &&
        previousRun != runStatus) {
      changes.add(
        PRChange(
          type: PRChangeType.reviewStatusChanged,
          pr: pr,
          previousRunStatus: previousRun,
        ),
      );
    }
  }
  return changes;
}

/// Estados conocidos del snapshot en formato `id → state`.
Map<String, String> statesMap(List<PullRequest> prs) => {
  for (final pr in prs) pr.id: pr.state,
};

/// Estados de revisión de Kody en formato `id → runStatus`.
Map<String, String> runStatusesMap(List<PullRequest> prs) => {
  for (final pr in prs)
    if (pr.runStatus != null) pr.id: pr.runStatus!,
};

/// Estados finales (informativo; la expulsión es por ausencias, ver
/// [mergeSnapshots]).
const Set<String> kTerminalStates = {'closed', 'merged'};

/// Sondeos consecutivos sin aparecer tras los cuales un PR ausente se
/// expulsa del snapshot (review Kody, PR #4).
const int kEvictionMisses = 3;

/// Resultado de [mergeSnapshots]: snapshot fusionado y contadores de
/// ausencias actualizados.
typedef SnapshotMerge = ({List<PullRequest> prs, Map<String, int> missCounts});

/// Fusiona el snapshot anterior con la página actual de resultados.
///
/// - La lista actual prevalece por id y resetea cualquier contador.
/// - Un PR **no terminal** ausente (probablemente en otra página) se
///   conserva sin contador: el límite de 200 entradas ordenado por
///   `updatedAt` acota su permanencia de forma natural.
/// - Un PR **terminal** (closed/merged) ausente se retiene durante
///   [maxMisses] sondeos consecutivos y luego se expulsa. Así un PR
///   reabierto pronto genera cambio de estado (no falso "nuevo PR"),
///   mientras que los muertos no se acumulan indefinidamente
///   (reviews de Kody, PR #4).
SnapshotMerge mergeSnapshots(
  List<PullRequest> previous,
  List<PullRequest> current, {
  Map<String, int> missCounts = const {},
  int maxMisses = kEvictionMisses,
}) {
  final byId = {for (final pr in current) pr.id: pr};
  final misses = <String, int>{};

  for (final pr in previous) {
    if (byId.containsKey(pr.id)) continue; // presente: contador a cero.
    final isTerminal = kTerminalStates.contains(pr.state.toLowerCase());
    if (!isTerminal) {
      byId[pr.id] = pr;
      continue;
    }
    final count = (missCounts[pr.id] ?? 0) + 1;
    if (count < maxMisses) {
      byId[pr.id] = pr;
      misses[pr.id] = count;
    }
    // count >= maxMisses: expulsado (y sin contador).
  }
  return (prs: byId.values.toList(), missCounts: misses);
}
