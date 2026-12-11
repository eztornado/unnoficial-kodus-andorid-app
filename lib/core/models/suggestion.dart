/// Sugerencia de review de Kody para un PR.
///
/// Shape real: `PullRequestSuggestionDto` en
/// `apps/api/src/dtos/pull-request-suggestions-response.dto.ts` de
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
  });

  final String id;
  final String? summary;
  final String? content;
  final String? severity;
  final String? label;
  final String? filePath;
  final int? relevantLinesStart;

  factory Suggestion.fromJson(Map<String, dynamic> json) {
    String? str(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v != null && v.toString().isNotEmpty) return v.toString();
      }
      return null;
    }

    final lines = json['relevantLinesStart'] ?? json['relevant_lines_start'];
    return Suggestion(
      id: str(['id', 'uuid']) ?? 'unknown',
      summary: str(['oneSentenceSummary', 'one_sentence_summary', 'summary']),
      content: str(['suggestionContent', 'suggestion_content', 'content']),
      severity: str(['severity', 'priority']),
      label: str(['label', 'category']),
      filePath: str(['filePath', 'file_path']),
      relevantLinesStart: lines is int ? lines : int.tryParse(lines?.toString() ?? ''),
    );
  }

  /// Severidad normalizada en minúsculas ('critical', 'high', 'medium', 'low').
  String get normalizedSeverity => (severity ?? 'medium').toLowerCase();

  /// `file:line` o `pr` cuando no hay fichero asociado.
  String get locationLabel =>
      filePath == null || filePath!.isEmpty
          ? 'nivel PR'
          : '$filePath${relevantLinesStart != null ? ':$relevantLinesStart' : ''}';
}

/// Respuesta de `GET /pull-requests/suggestions`: sugerencias agrupadas por
/// fichero y a nivel de PR.
class PRSuggestions {
  const PRSuggestions({required this.files, required this.prLevel});

  final List<Suggestion> files;
  final List<Suggestion> prLevel;

  bool get isEmpty => files.isEmpty && prLevel.isEmpty;
  int get totalCount => files.length + prLevel.length;
}
