/// Datos de consumo de tokens para la pantalla "Uso" y el Cockpit.
///
/// Shape real: `UsageOverviewReportContract` en
/// `libs/analytics/domain/token-usage/types/tokenUsage.types.ts` de
/// kodustech/kodus-ai. Parseo tolerante.
class UsageOverview {
  const UsageOverview({
    required this.totalTokens,
    required this.totalCost,
    required this.daily,
    required this.byModel,
  });

  /// Total de tokens del periodo.
  final int totalTokens;

  /// Coste total del periodo (USD).
  final double totalCost;

  /// Serie diaria (`YYYY-MM-DD` → tokens).
  final List<DailyUsage> daily;

  /// Desglose por modelo.
  final List<ModelUsage> byModel;

  bool get isEmpty =>
      totalTokens == 0 && totalCost == 0 && daily.isEmpty && byModel.isEmpty;

  factory UsageOverview.fromJson(Map<String, dynamic> json) {
    int asInt(Object? v) =>
        v is int ? v : int.tryParse(v?.toString() ?? '') ?? 0;
    double asDouble(Object? v) {
      if (v is num) return v.toDouble();
      return double.tryParse(v?.toString() ?? '') ?? 0.0;
    }

    final totals = (json['totals'] as Map<String, dynamic>?) ?? const {};
    final totalCostJson =
        (json['totalCost'] as Map<String, dynamic>?) ?? const {};
    final dailyList = (json['daily'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((d) => DailyUsage(date: d['date']?.toString() ?? '', tokens: asInt(d['total'])))
        .toList();
    final byModelList = (json['byModel'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((m) {
          final cost = (m['cost'] as Map<String, dynamic>?) ?? const {};
          return ModelUsage(
            model: m['model']?.toString() ?? 'desconocido',
            tokens: asInt(m['total']),
            cost: asDouble(cost['total']),
          );
        })
        .toList();

    return UsageOverview(
      totalTokens: asInt(totals['total']),
      totalCost: asDouble(totalCostJson['total']),
      daily: dailyList,
      byModel: byModelList,
    );
  }
}

/// Tokens consumidos en un día.
class DailyUsage {
  const DailyUsage({required this.date, required this.tokens});

  /// `YYYY-MM-DD`.
  final String date;
  final int tokens;
}

/// Consumo y coste por modelo de LLM.
class ModelUsage {
  const ModelUsage({
    required this.model,
    required this.tokens,
    required this.cost,
  });

  final String model;
  final int tokens;
  final double cost;
}
