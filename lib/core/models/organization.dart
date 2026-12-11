/// Modelos de la sección Organización: equipos y repositorios conectados.
///
/// Shapes reales de `team-response.dto.ts` (TeamSummaryDto) y
/// `code-management.response.dto.ts` (CodeManagementRepositoryDto) de
/// kodustech/kodus-ai. Parseo tolerante.
library;

/// Equipo de la organización.
class Team {
  const Team({required this.id, required this.name, this.status});

  final String id;
  final String name;
  final String? status;

  factory Team.fromJson(Map<String, dynamic> json) {
    return Team(
      id: json['uuid']?.toString() ?? json['id']?.toString() ?? 'unknown',
      name: json['name']?.toString() ?? 'Sin nombre',
      status: json['status']?.toString(),
    );
  }
}

/// Repositorio conectado a la organización.
class CodeRepository {
  const CodeRepository({
    required this.id,
    required this.name,
    required this.fullName,
    this.httpUrl,
    this.language,
    this.visibility,
    this.selected = false,
    this.defaultBranch,
  });

  final String id;
  final String name;
  final String fullName;
  final String? httpUrl;
  final String? language;
  final String? visibility;
  final bool selected;
  final String? defaultBranch;

  factory CodeRepository.fromJson(Map<String, dynamic> json) {
    bool boolOf(Object? v) => v is bool ? v : v?.toString() == 'true';
    String? str(Object? v) =>
        v == null || v.toString().isEmpty ? null : v.toString();
    return CodeRepository(
      id: json['id']?.toString() ?? 'unknown',
      name: json['name']?.toString() ?? 'Sin nombre',
      fullName: json['full_name']?.toString() ?? json['name']?.toString() ?? '',
      httpUrl: str(json['http_url']),
      language: str(json['language']),
      visibility: str(json['visibility']),
      selected: boolOf(json['selected']),
      defaultBranch: str(json['default_branch']),
    );
  }
}
