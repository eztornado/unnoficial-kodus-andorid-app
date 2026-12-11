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
        return 'Nuevo PR #$n en ${pr.repository}';
      case PRChangeType.stateChanged:
        return 'PR #$n (${pr.repository}): ${previousState ?? '?'} → '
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

/// Estados finales: un PR con uno de ellos que deja de aparecer en la
/// respuesta deja de vigilarse (review Kody, PR #4).
const Set<String> kTerminalStates = {'closed', 'merged'};

/// Fusiona el snapshot anterior con la página actual de resultados.
///
/// La lista actual prevalece por id; los PRs que no vengan en la página
/// (paginación) se conservan con su último estado conocido **salvo que
/// estén en estado terminal** (closed/merged), que se descartan para no
/// acumular entradas muertas que desplacen PRs reales del límite de 200.
List<PullRequest> mergeSnapshots(
  List<PullRequest> previous,
  List<PullRequest> current,
) {
  final byId = {for (final pr in current) pr.id: pr};
  for (final pr in previous) {
    final isTerminal = kTerminalStates.contains(pr.state.toLowerCase());
    if (!byId.containsKey(pr.id) && !isTerminal) {
      byId[pr.id] = pr;
    }
  }
  return byId.values.toList();
}
