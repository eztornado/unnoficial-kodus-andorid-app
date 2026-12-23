/// Sugerencia de review de Kody para un PR.
///
/// Shape real: `PullRequestSuggestion` en
/// `apps/web/src/lib/services/pull-requests/types.ts` de
/// kodustech/kodus-ai. El parseo es tolerante (campos opcionales).
class Suggestion {
  const Suggestion({
    required this.id,
    this.summary,
    this.content,
    this.severity,
    this.label,
    this.filePath,
    this.relevantLinesStart,
    this.relevantLinesEnd,
    this.language,
    this.existingCode,
    this.improvedCode,
    this.deliveryStatus,
    this.createdAt,
  });

  final String id;

  /// Resumen de una frase (`oneSentenceSummary`).
  final String? summary;

  /// Cuerpo de la sugerencia (`suggestionContent`).
  final String? content;

  final String? severity;

  /// Categoría (`label`): Maintainability, Security, Performance…
  final String? label;

  final String? filePath;
  final int? relevantLinesStart;
  final int? relevantLinesEnd;
  final String? language;

  /// Código original sobre el que aplica la sugerencia.
  final String? existingCode;

  /// Código propuesto por Kody.
  final String? improvedCode;

  /// `sent`, `not_sent`, `failed`, `failed_lines_mismatch`…
  final String? deliveryStatus;

  final DateTime? createdAt;

  factory Suggestion.fromJson(Map<String, dynamic> json) {
    String? str(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v != null && v.toString().isNotEmpty) return v.toString();
      }
      return null;
    }

    int? intOf(Object? value) {
      if (value is int) return value;
      return int.tryParse(value?.toString() ?? '');
    }

    return Suggestion(
      id: str(['id', 'uuid']) ?? 'unknown',
      summary: str(['oneSentenceSummary', 'one_sentence_summary', 'summary']),
      content: str(['suggestionContent', 'suggestion_content', 'content']),
      severity: str(['severity', 'priority']),
      label: str(['label', 'category']),
      filePath: str(['filePath', 'file_path']),
      relevantLinesStart: intOf(
        json['relevantLinesStart'] ?? json['relevant_lines_start'],
      ),
      relevantLinesEnd: intOf(
        json['relevantLinesEnd'] ?? json['relevant_lines_end'],
      ),
      language: str(['language']),
      existingCode: str(['existingCode', 'existing_code']),
      improvedCode: str(['improvedCode', 'improved_code']),
      deliveryStatus: str(['deliveryStatus', 'delivery_status']),
      createdAt: DateTime.tryParse(
        json['createdAt']?.toString() ?? json['created_at']?.toString() ?? '',
      ),
    );
  }

  /// Severidad normalizada en minúsculas ('critical', 'high', 'medium', 'low').
  String get normalizedSeverity => (severity ?? 'medium').toLowerCase();

  /// Categoría legible de la sugerencia.
  String get categoryLabel =>
      label == null || label!.isEmpty ? 'Other' : label!;

  /// `file:line` o `pr` cuando no hay fichero asociado.
  String get locationLabel {
    if (filePath == null || filePath!.isEmpty) return 'nivel PR';
    if (relevantLinesStart == null) return filePath!;
    if (relevantLinesEnd != null && relevantLinesEnd != relevantLinesStart) {
      return '$filePath:$relevantLinesStart-$relevantLinesEnd';
    }
    return '$filePath:$relevantLinesStart';
  }

  /// ¿La sugerencia llegó a publicarse en el PR?
  bool get isSent => (deliveryStatus ?? '').toLowerCase() == 'sent';
}

/// Respuesta de `GET /pull-requests/suggestions`: sugerencias agrupadas por
/// fichero y a nivel de PR.
class PRSuggestions {
  const PRSuggestions({
    required this.files,
    required this.prLevel,
    this.repositoryFullName,
  });

  final List<Suggestion> files;
  final List<Suggestion> prLevel;
  final String? repositoryFullName;

  bool get isEmpty => files.isEmpty && prLevel.isEmpty;
  int get totalCount => files.length + prLevel.length;

  /// Conteo por severidad (solo sugerencias de archivo, como el web).
  Map<String, int> get severityCounts {
    final counts = <String, int>{};
    for (final s in files) {
      counts[s.normalizedSeverity] = (counts[s.normalizedSeverity] ?? 0) + 1;
    }
    return counts;
  }

  /// Conteo por categoría.
  Map<String, int> get categoryCounts {
    final counts = <String, int>{};
    for (final s in [...files, ...prLevel]) {
      counts[s.categoryLabel] = (counts[s.categoryLabel] ?? 0) + 1;
    }
    return counts;
  }

  /// Agrupa las sugerencias de archivo por ruta.
  Map<String, List<Suggestion>> get byFile {
    final groups = <String, List<Suggestion>>{};
    for (final s in files) {
      final path = (s.filePath == null || s.filePath!.isEmpty)
          ? 'Sin archivo'
          : s.filePath!;
      groups.putIfAbsent(path, () => []).add(s);
    }
    return groups;
  }
}
