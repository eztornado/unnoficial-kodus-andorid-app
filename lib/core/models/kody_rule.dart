/// Reglas de review de Kody: reglas activas de la organización y catálogo
/// de la Biblioteca.
///
/// Shapes reales de `apps/api/src/dtos/kody-rules-response.dto.ts` de
/// kodustech/kodus-ai (KodyRuleDto, KodyRulesLibraryRuleDto,
/// KodyRulesPaginationDto). Parseo tolerante.
library;

/// Regla activa en la organización (`find-by-organization-id`).
class KodyRule {
  const KodyRule({
    required this.id,
    required this.title,
    required this.rule,
    this.severity,
    this.status,
    this.scope,
    this.path,
  });

  final String id;
  final String title;
  final String rule;
  final String? severity;
  final String? status;
  final String? scope;
  final String? path;

  factory KodyRule.fromJson(Map<String, dynamic> json) {
    return KodyRule(
      id: json['uuid']?.toString() ?? 'unknown',
      title: json['title']?.toString() ?? 'Sin título',
      rule: json['rule']?.toString() ?? '',
      severity: json['severity']?.toString(),
      status: json['status']?.toString(),
      scope: json['scope']?.toString(),
      path: json['path']?.toString(),
    );
  }
}

/// Regla del catálogo público (`find-library-kody-rules`).
class LibraryRule {
  const LibraryRule({
    required this.id,
    required this.title,
    required this.rule,
    this.whyImportant,
    this.severity,
    this.language,
    this.scope,
    this.buckets = const [],
    this.positiveCount = 0,
    this.negativeCount = 0,
    this.badExample,
    this.goodExample,
  });

  final String id;
  final String title;
  final String rule;
  final String? whyImportant;
  final String? severity;
  final String? language;
  final String? scope;
  final List<String> buckets;
  final int positiveCount;
  final int negativeCount;
  final String? badExample;
  final String? goodExample;

  factory LibraryRule.fromJson(Map<String, dynamic> json) {
    int num(Object? v) =>
        v is int ? v : int.tryParse(v?.toString() ?? '') ?? 0;
    String? str(Object? v) =>
        v == null || v.toString().isEmpty ? null : v.toString();

    return LibraryRule(
      id: json['uuid']?.toString() ?? 'unknown',
      title: json['title']?.toString() ?? 'Sin título',
      rule: json['rule']?.toString() ?? '',
      whyImportant: str(json['why_is_this_important']),
      severity: str(json['severity']),
      language: str(json['language']),
      scope: str(json['scope']),
      buckets: (json['buckets'] as List<dynamic>? ?? const [])
          .map((b) => b.toString())
          .toList(),
      positiveCount: num(json['positiveCount']),
      negativeCount: num(json['negativeCount']),
      badExample: str(json['bad_example']),
      goodExample: str(json['good_example']),
    );
  }
}

/// Página del catálogo de la Biblioteca.
class RulesLibraryPage {
  const RulesLibraryPage({
    required this.rules,
    required this.currentPage,
    required this.totalPages,
    required this.totalItems,
  });

  final List<LibraryRule> rules;
  final int currentPage;
  final int totalPages;
  final int totalItems;

  bool get hasMore => currentPage < totalPages;

  factory RulesLibraryPage.fromJson(Map<String, dynamic> json) {
    int num(Object? v) =>
        v is int ? v : int.tryParse(v?.toString() ?? '') ?? 0;
    // Tolerante a dos shapes (review Kody, PR #11): el payload puede venir
    // ya desempaquetado por el cliente (KodyRulesLibraryDataDto: `data` =
    // lista + `pagination`) o con el wrapper ApiResponseBaseDto adicional;
    // algunas instancias también exponen las reglas bajo `_rules`.
    var payload = json;
    if (payload['data'] is Map<String, dynamic>) {
      payload = payload['data'] as Map<String, dynamic>;
    }
    final rawRules = payload['_rules'] ?? payload['data'];
    final pagination =
        (payload['pagination'] as Map<String, dynamic>?) ?? const {};
    return RulesLibraryPage(
      rules: (rawRules as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LibraryRule.fromJson)
          .toList(),
      currentPage: num(pagination['currentPage']),
      totalPages: num(pagination['totalPages']),
      totalItems: num(pagination['totalItems']),
    );
  }
}
