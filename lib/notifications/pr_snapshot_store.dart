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
