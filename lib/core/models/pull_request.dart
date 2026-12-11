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
        pick(['id', 'uuid', 'pullRequestUuid', '_id']).isNotEmpty
            ? pick(['id', 'uuid', 'pullRequestUuid', '_id'])
            : pick(['number', 'pullNumber']);

    final numberValue = json['number'] ?? json['pullNumber'];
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

    return PullRequest(
      id: id.isEmpty ? 'unknown' : id,
      title: pick(['title', 'pullRequestTitle', 'name']),
      repository: repository,
      repositoryId: repositoryId,
      state: (pick(['state', 'status', 'reviewStatus'])).isEmpty
          ? 'unknown'
          : pick(['state', 'status', 'reviewStatus']),
      number: number,
      author: pick(['author', 'user', 'createdBy']),
      updatedAt: updatedAt,
      url: pick(['url', 'htmlUrl', 'html_url']),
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
