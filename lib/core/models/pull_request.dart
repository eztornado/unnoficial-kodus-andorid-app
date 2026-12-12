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
