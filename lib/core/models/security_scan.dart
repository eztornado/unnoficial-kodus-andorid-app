/// Escaneo profundo (Deep Scan) de seguridad de Kody.
///
/// Shape real: `SecurityScanRecord` en
/// `libs/security-scan/domain/security-scan.types.ts` de kodustech/kodus-ai.
/// Parseo tolerante.
library;

/// Estados de un escaneo (SecurityScanStatus).
const kScanStatuses = {
  'queued': 'EN COLA',
  'running': 'EJECUTANDO',
  'completed': 'COMPLETADO',
  'stopped_by_budget': 'PRESUPUESTO',
  'failed': 'FALLIDO',
  'cancelled': 'CANCELADO',
};

/// Un escaneo de un repositorio.
class SecurityScan {
  const SecurityScan({
    required this.id,
    required this.repository,
    required this.status,
    this.mode,
    this.modelName,
    this.unitsTotal = 0,
    this.unitsDone = 0,
    this.findingsCreated,
    this.findingsStillOpen,
    this.spendUsd,
    this.error,
    this.startedAt,
    this.finishedAt,
    this.createdAt,
  });

  final String id;
  final String repository;
  final String status;
  final String? mode;
  final String? modelName;
  final int unitsTotal;
  final int unitsDone;
  final int? findingsCreated;
  final int? findingsStillOpen;
  final double? spendUsd;
  final String? error;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final DateTime? createdAt;

  String get statusLabel => kScanStatuses[status.toLowerCase()] ?? status.toUpperCase();

  /// Progreso 0–1 para la barra; `null` si no hay unidades.
  double? get progressFraction =>
      unitsTotal == 0 ? null : (unitsDone / unitsTotal).clamp(0.0, 1.0);

  factory SecurityScan.fromJson(Map<String, dynamic> json) {

    final repoJson = json['repository'];
    final repository = repoJson is Map<String, dynamic>
        ? (repoJson['fullName'] ?? repoJson['full_name'] ?? repoJson['name'] ?? '')
              .toString()
        : 'repositorio';

    final outcome = (json['outcome'] as Map<String, dynamic>?) ?? const {};
    final spend = (json['spend'] as Map<String, dynamic>?) ?? const {};
    final progress = (json['progress'] as List<dynamic>? ?? const []);
    final unitsDone = progress
        .whereType<Map<String, dynamic>>()
        .where((p) => p['state'] == 'done')
        .length;

    return SecurityScan(
      id: json['uuid']?.toString() ?? 'unknown',
      repository: repository,
      status: json['status']?.toString() ?? 'unknown',
      mode: json['mode']?.toString(),
      modelName: json['modelName']?.toString(),
      unitsTotal: (json['units'] as List<dynamic>? ?? const []).length,
      unitsDone: unitsDone,
      findingsCreated: outcome['created'] is int
          ? outcome['created'] as int
          : int.tryParse(outcome['created']?.toString() ?? ''),
      findingsStillOpen: outcome['stillOpen'] is int
          ? outcome['stillOpen'] as int
          : int.tryParse(outcome['stillOpen']?.toString() ?? ''),
      spendUsd: spend['usd'] is num
          ? (spend['usd'] as num).toDouble()
          : double.tryParse(spend['usd']?.toString() ?? ''),
      error: json['error']?.toString(),
      startedAt: DateTime.tryParse(json['startedAt']?.toString() ?? ''),
      finishedAt: DateTime.tryParse(json['finishedAt']?.toString() ?? ''),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
    );
  }
}
