/// Modelo mínimo de un Pull Request revisado por Kody.
///
/// El parseo es tolerante porque el shape exacto de
/// `GET /pull-requests/executions` se afinará contra una instancia real
/// (ver docs/HITO-1.md, §4).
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
    this.reviewsCount,
    this.reviewMode,
    this.headBranchRef,
    this.openedAt,
    this.runStatus,
    this.reviewTimeline = const [],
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

  /// Sugerencias enviadas por Kody (✓ verde en el panel).
  final int? suggestionsSent;

  /// Sugerencias sin resolver (⚠ rojo en el panel).
  final int? suggestionsUnresolved;

  /// Ejecuciones de review del PR (columna REVIEWS del panel).
  final int? reviewsCount;

  /// Modo de review: balanced, deep scan… (chip bajo la rama).
  final String? reviewMode;

  /// Rama head del PR.
  final String? headBranchRef;

  /// Cuándo se abrió el PR (texto "opened hace X" del panel).
  final DateTime? openedAt;

  /// Estado del run de review del API (automationExecution.status).
  final String? runStatus;

  /// Timeline de etapas de la revisión de Kody (codeReviewTimeline).
  final List<PRReviewStage> reviewTimeline;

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
        ? (repoJson['name'] ?? repoJson['fullName'] ?? repoJson['full_name'] ?? '')
              .toString()
        : pick(['repository', 'repo', 'repositoryName']);
    final repositoryId = repoJson is Map<String, dynamic>
        ? (repoJson['id'] ?? repoJson['uuid'] ?? repoJson['_id'])?.toString()
        : pick(['repositoryId', 'repoId']);

    final updatedRaw = json['updatedAt'] ?? json['updated_at'];
    final updatedAt = updatedRaw == null
        ? null
        : DateTime.tryParse(updatedRaw.toString());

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
          (authorRaw['username'] ?? authorRaw['name'] ?? authorRaw['id'] ?? '')
              .toString();
    } else if (authorRaw != null) {
      author = authorRaw.toString();
    }

    // Extras del execution 2.2.13 para la ficha estilo panel web.
    final suggestions = json['suggestionsCount'];
    final timeline = json['codeReviewTimeline'];
    final automation = json['automationExecution'];
    final openedRaw = json['openedAt'];

    return PullRequest(
      id: id.isEmpty ? 'unknown' : id,
      title: pick(['title', 'pullRequestTitle', 'name']),
      repository: repository,
      repositoryId: repositoryId,
      state: state.isEmpty ? 'unknown' : state,
      number: number,
      author: author,
      updatedAt: updatedAt,
      url: pick(['url', 'prUrl', 'htmlUrl', 'html_url']),
      suggestionsSent:
          (suggestions is Map && suggestions['sent'] is num)
              ? (suggestions['sent'] as num).toInt()
              : null,
      suggestionsUnresolved:
          (suggestions is Map && suggestions['unresolved'] is num)
              ? (suggestions['unresolved'] as num).toInt()
              : null,
      reviewsCount: timeline is List ? timeline.length : null,
      reviewMode: json['reviewMode']?.toString(),
      headBranchRef: json['headBranchRef']?.toString(),
      openedAt: openedRaw == null
          ? null
          : DateTime.tryParse(openedRaw.toString()),
      runStatus:
          (automation is Map ? automation['status'] : null)?.toString(),
      reviewTimeline: (json['codeReviewTimeline'] as List<dynamic>?)
          ?.whereType<Map<String, dynamic>>()
          .map(PRReviewStage.fromJson)
          .toList() ??
          const [],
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
  };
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

/// Combinación de totales + resumen para la pantalla de PRs.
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

/// Una etapa del timeline de revisión de Kody (`codeReviewTimeline`).
class PRReviewStage {
  const PRReviewStage({
    required this.stageLabel,
    required this.status,
    this.createdAt,
    this.finishedAt,
    this.visibility,
    this.message,
  });

  /// Etiqueta legible ("Agent-Based Code Review", "Kody Review Finished"…).
  final String stageLabel;
  final String status;
  final DateTime? createdAt;
  final DateTime? finishedAt;

  /// 'primary' (etapas visibles al usuario) o 'secondary' (internas).
  final String? visibility;
  final String? message;

  factory PRReviewStage.fromJson(Map<String, dynamic> json) {
    final metadata = json['metadata'];
    return PRReviewStage(
      stageLabel:
          (json['stageLabel'] ?? json['stageName'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
      finishedAt: DateTime.tryParse(json['finishedAt']?.toString() ?? ''),
      visibility:
          metadata is Map ? metadata['visibility']?.toString() : null,
      message: json['message']?.toString(),
    );
  }
}
