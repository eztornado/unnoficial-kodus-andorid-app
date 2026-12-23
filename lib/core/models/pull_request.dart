/// Modelo de un Pull Request revisado por Kody.
///
/// El parseo es tolerante con las variantes del API (`GET
/// /pull-requests/executions`): cada item es una ejecución de review, pero
/// comparte identidad de PR (`prId`, `repositoryId`, `prNumber`) entre runs.
class PullRequest {
  const PullRequest({
    required this.id,
    required this.title,
    required this.repository,
    required this.state,
    this.number,
    this.author,
    this.updatedAt,
    this.url,
    this.repositoryId,
    this.suggestionsSent,
    this.suggestionsUnresolved,
    this.suggestionsFiltered,
    this.suggestionsFailed,
    this.suggestionsBySeverity = const {},
    this.reviewsCount,
    this.reviewMode,
    this.headBranchRef,
    this.baseBranchRef,
    this.openedAt,
    this.createdAt,
    this.runStatus,
    this.runError,
    this.runCreatedAt,
    this.runUpdatedAt,
    this.prId,
    this.provider,
    this.isDraft = false,
    this.approvalDecisionKind,
    this.approvalReason,
    this.timeline = const [],
  });

  final String id;
  final String title;
  final String repository;
  final String state;
  final int? number;
  final String? author;
  final DateTime? updatedAt;
  final String? url;

  /// Id interno del repositorio en Kodus (necesario para identificar el PR
  /// en `GET /pull-requests/suggestions` cuando no hay URL).
  final String? repositoryId;

  /// Id del PR compartido entre ejecuciones (el web agrupa por `prId`).
  final String? prId;

  /// Sugerencias enviadas por Kody (✓ verde en el panel).
  final int? suggestionsSent;

  /// Sugerencias sin resolver (⚠ rojo en el panel).
  final int? suggestionsUnresolved;

  /// Sugerencias retenidas por la configuración (filtro del panel).
  final int? suggestionsFiltered;

  /// Sugerencias que Kody intentó publicar y fallaron.
  final int? suggestionsFailed;

  /// Conteo por severidad (`critical`, `high`, `medium`, `low`).
  final Map<String, int> suggestionsBySeverity;

  /// Ejecuciones de review del PR (columna REVIEWS del panel).
  final int? reviewsCount;

  /// Modo de review: balanced, heavy, ultra…
  final String? reviewMode;

  /// Rama head del PR.
  final String? headBranchRef;

  /// Rama base del PR.
  final String? baseBranchRef;

  /// Cuándo se abrió el PR.
  final DateTime? openedAt;

  /// Cuándo se creó el PR en el proveedor.
  final DateTime? createdAt;

  /// Estado del run de review del API (`automationExecution.status`).
  final String? runStatus;

  /// Error del run de review, si lo hubo.
  final String? runError;

  /// Inicio / fin del run de review.
  final DateTime? runCreatedAt;
  final DateTime? runUpdatedAt;

  /// Proveedor Git: GITHUB, GITLAB, BITBUCKET, AZURE_REPOS.
  final String? provider;

  final bool isDraft;

  /// Decisión de aprobación del último run (`approve`/`hold`/…).
  final String? approvalDecisionKind;
  final String? approvalReason;

  /// Etapas de `codeReviewTimeline`.
  final List<ReviewTimelineStage> timeline;

  /// Identidad lógica del PR para agrupar ejecuciones.
  String get groupKey {
    if (repositoryId != null &&
        repositoryId!.isNotEmpty &&
        number != null) {
      return '$repositoryId#$number';
    }
    if (prId != null && prId!.isNotEmpty) return prId!;
    if (number != null) return '${repository.toLowerCase()}#$number';
    return id;
  }

  /// Fecha de referencia para ordenar (igual que el panel: run más reciente).
  DateTime? get activityAt =>
      runCreatedAt ?? runUpdatedAt ?? updatedAt ?? openedAt ?? createdAt;

  /// ¿La rama/PR está fusionado?
  bool get isMerged => state == 'merged';

  /// ¿El PR sigue abierto?
  bool get isOpen => state == 'open' || state == 'opened';

  /// ¿Tiene sugerencias enviadas?
  bool get hasSuggestions => (suggestionsSent ?? 0) > 0;

  /// Crea un [PullRequest] desde un item de la API, tolerando variantes de
  /// nombres de campo (`pullNumber`/`number`, `repository`/`repo`, …).
  factory PullRequest.fromJson(Map<String, dynamic> json) {
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v != null) return v.toString();
      }
      return '';
    }

    final id =
        pick(['id', 'uuid', 'prId', 'pullRequestUuid', '_id']).isNotEmpty
            ? pick(['id', 'uuid', 'prId', 'pullRequestUuid', '_id'])
            : pick(['number', 'pullNumber', 'prNumber']);

    final numberValue =
        json['number'] ?? json['pullNumber'] ?? json['prNumber'];
    final number = numberValue is int
        ? numberValue
        : int.tryParse(numberValue?.toString() ?? '');

    final repoJson = json['repository'];
    final repository = repoJson is Map<String, dynamic>
        ? (repoJson['name'] ??
                  repoJson['fullName'] ??
                  repoJson['full_name'] ??
                  '')
              .toString()
        : pick(['repositoryName', 'repository', 'repo', 'repositoryFullName']);
    final repositoryId = repoJson is Map<String, dynamic>
        ? (repoJson['id'] ?? repoJson['uuid'] ?? repoJson['_id'])?.toString()
        : pick(['repositoryId', 'repoId']);

    DateTime? date(List<String> keys) {
      for (final k in keys) {
        final raw = json[k];
        if (raw != null) {
          final parsed = DateTime.tryParse(raw.toString());
          if (parsed != null) return parsed;
        }
      }
      return null;
    }

    final updatedAt = date(['updatedAt', 'updated_at']);

    // El estado del PR: en los executions del API 2.2.13 llega `merged`
    // (bool), `closedAt` (ISO) y `status` — pero ese `status` es el estado
    // del RUN de review (success/failed…), no del PR: solo se acepta como
    // estado del PR si pertenece a los estados reales de PR (review Kody,
    // PR #25).
    String state;
    if (json['merged'] == true) {
      state = 'merged';
    } else if (json['closedAt'] != null || json['closed_at'] != null) {
      state = 'closed';
    } else {
      const prStates = {'open', 'closed', 'merged'};
      final candidate = pick(['state', 'prState']).toLowerCase();
      final statusCandidate = pick(['status']).toLowerCase();
      if (candidate.isNotEmpty) {
        state = candidate;
      } else if (prStates.contains(statusCandidate)) {
        state = statusCandidate;
      } else {
        state = 'unknown';
      }
    }

    // El autor puede llegar como objeto {username, name, id} en los
    // executions del API (PR #25) o como string plano.
    final authorRaw = json['author'] ?? json['user'];
    String author = '';
    if (authorRaw is Map<String, dynamic>) {
      author =
          (authorRaw['username'] ??
                  (authorRaw['name']?.toString().isNotEmpty == true
                      ? authorRaw['name']
                      : authorRaw['id']) ??
                  '')
              .toString();
    } else if (authorRaw != null) {
      author = authorRaw.toString();
    }

    final suggestions = json['suggestionsCount'];
    final timelineRaw = json['codeReviewTimeline'];
    final automation = json['automationExecution'];
    final openedRaw = json['openedAt'];

    Map<String, int> severityCounts = const {};
    if (suggestions is Map && suggestions['bySeverity'] is Map) {
      final raw = suggestions['bySeverity'] as Map;
      final parsed = <String, int>{};
      raw.forEach((key, value) {
        final n = value is num ? value.toInt() : int.tryParse('$value');
        if (n != null) parsed['$key'] = n;
      });
      severityCounts = parsed;
    }

    final timeline = timelineRaw is List
        ? timelineRaw
              .whereType<Map>()
              .map((e) => ReviewTimelineStage.fromJson(Map<String, dynamic>.from(e)))
              .toList()
        : const <ReviewTimelineStage>[];

    String? approvalKind;
    String? approvalReason;
    final decision = json['prApprovalDecision'] ?? json['approvalDecision'];
    if (decision is Map) {
      approvalKind = decision['kind']?.toString();
      approvalReason = decision['reason']?.toString();
    }

    int? intOf(Object? v) {
      if (v is num) return v.toInt();
      return int.tryParse(v?.toString() ?? '');
    }

    return PullRequest(
      id: id.isEmpty ? 'unknown' : id,
      title: pick(['title', 'pullRequestTitle', 'name']),
      repository: repository,
      repositoryId: (repositoryId ?? '').isEmpty ? null : repositoryId,
      prId: pick(['prId', 'pullRequestId', 'id', 'uuid']).isEmpty
          ? null
          : pick(['prId', 'pullRequestId', 'id', 'uuid']),
      state: state.isEmpty ? 'unknown' : state,
      number: number,
      author: author,
      updatedAt: updatedAt,
      url: pick(['url', 'prUrl', 'htmlUrl', 'html_url']),
      suggestionsSent: suggestions is Map ? intOf(suggestions['sent']) : null,
      suggestionsUnresolved: suggestions is Map
          ? intOf(suggestions['unresolved'])
          : null,
      suggestionsFiltered: suggestions is Map
          ? intOf(suggestions['filtered'])
          : null,
      suggestionsFailed: suggestions is Map
          ? intOf(suggestions['failed'])
          : null,
      suggestionsBySeverity: severityCounts,
      reviewsCount: timelineRaw is List ? timelineRaw.length : null,
      reviewMode: json['reviewMode']?.toString(),
      headBranchRef: json['headBranchRef']?.toString(),
      baseBranchRef: json['baseBranchRef']?.toString(),
      openedAt: openedRaw == null
          ? null
          : DateTime.tryParse(openedRaw.toString()),
      createdAt: date(['createdAt', 'created_at']),
      runStatus:
          (automation is Map ? automation['status'] : null)?.toString(),
      runError:
          (automation is Map ? automation['errorMessage'] : null)?.toString(),
      runCreatedAt: automation is Map
          ? DateTime.tryParse(automation['createdAt']?.toString() ?? '')
          : null,
      runUpdatedAt: automation is Map
          ? DateTime.tryParse(automation['updatedAt']?.toString() ?? '')
          : null,
      provider: json['provider']?.toString(),
      isDraft: json['isDraft'] == true,
      approvalDecisionKind: approvalKind,
      approvalReason: approvalReason,
      timeline: timeline,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'repository': repository,
    if (repositoryId != null) 'repositoryId': repositoryId,
    'state': state,
    if (number != null) 'number': number,
    if (author != null) 'author': author,
    if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
    if (url != null) 'url': url,
    if (openedAt != null) 'openedAt': openedAt!.toIso8601String(),
    if (reviewMode != null) 'reviewMode': reviewMode,
    if (headBranchRef != null) 'headBranchRef': headBranchRef,
    if (runStatus != null) 'runStatus': runStatus,
  };
}

/// Etapa de la línea de tiempo de un run (`codeReviewTimeline`).
class ReviewTimelineStage {
  const ReviewTimelineStage({
    required this.status,
    this.stageName,
    this.stageLabel,
    this.message,
    this.createdAt,
    this.finishedAt,
  });

  final String status;
  final String? stageName;
  final String? stageLabel;
  final String? message;
  final DateTime? createdAt;
  final DateTime? finishedAt;

  String get label {
    if (stageLabel != null && stageLabel!.isNotEmpty) return stageLabel!;
    if (stageName != null && stageName!.isNotEmpty) return stageName!;
    return 'Stage';
  }

  factory ReviewTimelineStage.fromJson(Map<String, dynamic> json) {
    return ReviewTimelineStage(
      status: json['status']?.toString() ?? 'pending',
      stageName: json['stageName']?.toString(),
      stageLabel: json['stageLabel']?.toString(),
      message: json['message']?.toString(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
      finishedAt: DateTime.tryParse(json['finishedAt']?.toString() ?? ''),
    );
  }
}

/// Grupo de ejecuciones de un mismo PR: la más reciente + el historial.
class PullRequestGroup {
  const PullRequestGroup({required this.latest, required this.executions});

  final PullRequest latest;
  final List<PullRequest> executions;

  int get reviewCount => executions.length;

  bool get hasMultipleRuns => executions.length > 1;
}

/// Agrupa ejecuciones individuales por PR, ordenando por actividad reciente.
List<PullRequestGroup> groupPullRequests(List<PullRequest> executions) {
  final byPr = <String, List<PullRequest>>{};
  for (final pr in executions) {
    byPr.putIfAbsent(pr.groupKey, () => []).add(pr);
  }
  DateTime timeOf(PullRequest p) =>
      p.activityAt ?? DateTime.fromMillisecondsSinceEpoch(0);

  final groups = byPr.values.map((list) {
    final sorted = [...list]..sort((a, b) => timeOf(b).compareTo(timeOf(a)));
    return PullRequestGroup(latest: sorted.first, executions: sorted);
  }).toList();

  groups.sort((a, b) => timeOf(b.latest).compareTo(timeOf(a.latest)));
  return groups;
}

/// Totales de `GET /pull-requests/executions/totals` (chips del panel).
class PullRequestTotals {
  const PullRequestTotals({this.totalExecutions = 0, this.distinctPrs = 0});

  final int totalExecutions;
  final int distinctPrs;
}

/// Resumen diario de `GET /pull-requests/executions/summary` (chips del
/// panel: Reviewed today / Needs attention / …).
class PullRequestSummary {
  const PullRequestSummary({
    this.reviewedToday = 0,
    this.needsAttention = 0,
    this.erroredToday = 0,
    this.awaitingReview = 0,
  });

  final int reviewedToday;
  final int needsAttention;
  final int erroredToday;
  final int awaitingReview;
}

/// Combinación de totales + resumen para la pantalla de Reviews.
class PullRequestStats {
  const PullRequestStats({
    this.totalExecutions = 0,
    this.distinctPrs = 0,
    this.reviewedToday = 0,
    this.needsAttention = 0,
    this.erroredToday = 0,
    this.awaitingReview = 0,
  });

  final int totalExecutions;
  final int distinctPrs;
  final int reviewedToday;
  final int needsAttention;
  final int erroredToday;
  final int awaitingReview;
}
