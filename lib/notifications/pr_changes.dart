import '../core/models/pull_request.dart';

/// Tipo de cambio detectado en un Pull Request vigilado.
enum PRChangeType { newPR, stateChanged }

/// Un cambio detectado sobre un PR: entrada nueva o cambio de estado.
class PRChange {
  const PRChange({
    required this.type,
    required this.pr,
    this.previousState,
  });

  final PRChangeType type;
  final PullRequest pr;

  /// Estado anterior cuando [type] es [PRChangeType.stateChanged].
  final String? previousState;

  /// Título legible para notificaciones.
  String get title {
    final n = pr.number ?? 0;
    switch (type) {
      case PRChangeType.newPR:
        return 'Nueva review #$n en ${pr.repository}';
      case PRChangeType.stateChanged:
        return 'Review #$n (${pr.repository}): ${previousState ?? '?'} → '
            '${pr.state}';
    }
  }
}

/// Compara la lista actual de PRs con el snapshot anterior y devuelve los
/// cambios (nuevos PRs y cambios de estado), ignorando repos silenciados.
List<PRChange> detectChanges(
  List<PullRequest> current,
  Map<String, String> previousStates, {
  Set<String> mutedRepos = const {},
  Set<String> mutedIds = const {},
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
    } else if (previous != pr.state) {
      changes.add(
        PRChange(
          type: PRChangeType.stateChanged,
          pr: pr,
          previousState: previous,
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
