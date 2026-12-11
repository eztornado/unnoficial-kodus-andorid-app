/// Configuración de review a nivel organización
/// (`find-by-key?key=review_mode_config`). Shape documentado en el ejemplo
/// del controller `organization-parameters` de kodustech/kodus-ai:
/// `{ mode: 'comment', threshold: 'medium' }`. Parseo tolerante.
class ReviewSettings {
  const ReviewSettings({this.mode, this.threshold});

  /// Modo de review (ej. 'comment').
  final String? mode;

  /// Umbral mínimo de severidad para comentar (ej. 'medium').
  final String? threshold;

  bool get isEmpty =>
      (mode == null || mode!.isEmpty) &&
      (threshold == null || threshold!.isEmpty);

  factory ReviewSettings.fromJson(Map<String, dynamic> json) {
    String? str(Object? v) =>
        v == null || v.toString().isEmpty ? null : v.toString();
    return ReviewSettings(
      mode: str(json['mode']),
      threshold: str(json['threshold'] ?? json['severityThreshold']),
    );
  }
}
