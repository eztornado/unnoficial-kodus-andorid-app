/// Validación de datos del cockpit (`GET /cockpit/validate` →
/// CockpitValidation de libs/cockpit/domain/types.ts). Parseo tolerante.
library;

class CockpitValidation {
  const CockpitValidation({required this.hasData, this.pullRequestsCount});

  final bool hasData;
  final int? pullRequestsCount;

  factory CockpitValidation.fromJson(Map<String, dynamic> json) {
    final hasData = json['hasData'] is bool
        ? json['hasData'] as bool
        : json['hasData']?.toString() == 'true';
    final count = json['pullRequestsCount'];
    return CockpitValidation(
      hasData: hasData,
      pullRequestsCount:
          count is int ? count : int.tryParse(count?.toString() ?? ''),
    );
  }
}
