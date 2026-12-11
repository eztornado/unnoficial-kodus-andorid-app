/// Issue de seguridad/calidad detectado por Kody (Deep Scan).
///
/// Shape real: `IssueDto` en
/// `apps/api/src/dtos/issues-response.dto.ts` de kodustech/kodus-ai.
/// Parseo tolerante.
class Issue {
  const Issue({
    required this.id,
    required this.title,
    this.description,
    this.severity,
    this.label,
    this.status,
    this.filePath,
    this.repository,
    this.createdAt,
  });

  final String id;
  final String title;
  final String? description;
  final String? severity;
  final String? label;
  final String? status;
  final String? filePath;
  final String? repository;
  final DateTime? createdAt;

  factory Issue.fromJson(Map<String, dynamic> json) {
    String? str(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v != null && v.toString().isNotEmpty) return v.toString();
      }
      return null;
    }

    final repoJson = json['repository'];
    final repository = repoJson is Map<String, dynamic>
        ? (repoJson['full_name'] ?? repoJson['fullName'] ?? repoJson['name'] ?? '')
              .toString()
        : null;

    return Issue(
      id: str(['uuid', 'id']) ?? 'unknown',
      title: json['title']?.toString() ?? 'Sin título',
      description: json['description']?.toString(),
      severity: str(['severity']),
      label: str(['label', 'category']),
      status: str(['status']),
      filePath: str(['filePath', 'file_path']),
      repository: repository,
      createdAt: DateTime.tryParse(
        json['createdAt']?.toString() ?? json['created_at']?.toString() ?? '',
      ),
    );
  }

  /// Severidad normalizada ('critical', 'high', 'medium', 'low').
  String get normalizedSeverity => (severity ?? 'medium').toLowerCase();
}
