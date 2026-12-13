import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/models/pull_request.dart';

/// Persiste el último estado conocido de los PRs para poder detectar cambios
/// entre sondeos. Usa `shared_preferences` porque el snapshot no es
/// información sensible (los tokens van en secure storage).
class PRSnapshotStore {
  PRSnapshotStore(this._prefs);

  final SharedPreferences _prefs;

  static const _kSnapshot = 'kodus.prSnapshot';
  static const _kMissCounts = 'kodus.prMissCounts';
  static const _kRunStatuses = 'kodus.prRunStatuses';

  /// Límite de entradas para acotar el tamaño del JSON persistido.
  static const _maxEntries = 200;

  List<PullRequest> _decode(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(PullRequest.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<PullRequest>> loadAll() async => _decode(_prefs.getString(_kSnapshot));

  /// Mapa `id → state` del último sondeo.
  Future<Map<String, String>> loadStates() async => {
    for (final pr in await loadAll()) pr.id: pr.state,
  };

  /// Mapa `id → estado del run de review` del último sondeo (para detectar
  /// "En progreso" → "Success" — review Kody, PR #25).
  Future<Map<String, String>> loadRunStatuses() async {
    final raw = _prefs.getString(_kRunStatuses);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return {};
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveRunStatuses(Map<String, String> runStatuses) async {
    await _prefs.setString(_kRunStatuses, jsonEncode(runStatuses));
  }

  /// Repositorios presentes en el snapshot (para la UI de "repos vigilados").
  Future<Set<String>> repositories() async => {
    for (final pr in await loadAll())
      if (pr.repository.isNotEmpty) pr.repository,
  };

  /// Contador de sondeos consecutivos sin aparecer por PR (expulsión
  /// diferida de [mergeSnapshots]).
  Future<Map<String, int>> loadMissCounts() async {
    final raw = _prefs.getString(_kMissCounts);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return {};
      return decoded.map(
        (k, v) => MapEntry(k, int.tryParse(v.toString()) ?? 0),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> saveMissCounts(Map<String, int> counts) async {
    await _prefs.setString(_kMissCounts, jsonEncode(counts));
  }

  /// Guarda el snapshot truncado a [_maxEntries] (por `updatedAt`) y los
  /// contadores de ausencias, podando los contadores de PRs que quedaron
  /// fuera del snapshot para que no filten ni evicten al reingresar
  /// (review Kody, PR #4).
  Future<void> saveAll({
    required List<PullRequest> prs,
    required Map<String, int> missCounts,
  }) async {
    final sorted = [...prs]..sort(
      (a, b) => (b.updatedAt ?? DateTime(1970)).compareTo(
        a.updatedAt ?? DateTime(1970),
      ),
    );
    final kept = sorted.take(_maxEntries).toList();
    final keptIds = kept.map((pr) => pr.id).toSet();
    await _prefs.setString(_kSnapshot, jsonEncode(kept.map((pr) => pr.toJson()).toList()));
    await _prefs.setString(
      _kMissCounts,
      jsonEncode({
        for (final entry in missCounts.entries)
          if (keptIds.contains(entry.key)) entry.key: entry.value,
      }),
    );
  }

  Future<void> save(List<PullRequest> prs) async {
    // Mantén solo los _maxEntries más recientes según updatedAt.
    final sorted = [...prs]..sort(
      (a, b) => (b.updatedAt ?? DateTime(1970)).compareTo(
        a.updatedAt ?? DateTime(1970),
      ),
    );
    final limited = sorted.take(_maxEntries).map((pr) => pr.toJson()).toList();
    await _prefs.setString(_kSnapshot, jsonEncode(limited));
  }
}
