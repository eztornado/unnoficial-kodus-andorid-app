/// Utilidades de formato compartidas por la interfaz.
///
/// El panel web muestra cifras compactas, fechas ISO y tiempos relativos;
/// estas funciones replican ese lenguaje en la app.
library;

/// Tokens compactos: 12.4k, 1.2M.
String formatTokens(int tokens) {
  if (tokens >= 1000000) {
    final value = tokens / 1000000;
    return '${value >= 10 ? value.toStringAsFixed(0) : value.toStringAsFixed(1)}M';
  }
  if (tokens >= 1000) {
    final value = tokens / 1000;
    return '${value >= 10 ? value.toStringAsFixed(0) : value.toStringAsFixed(1)}k';
  }
  return '$tokens';
}

/// Importe en USD con dos decimales (o cuatro para importes muy pequeños).
String formatUsd(double value) {
  if (value == 0) return r'$0.00';
  if (value < 0.01) return '\$${value.toStringAsFixed(4)}';
  return '\$${value.toStringAsFixed(2)}';
}

/// Fecha ISO corta `YYYY-MM-DD`.
String formatIsoDate(DateTime date) {
  final d = date.toLocal();
  return '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

/// Fecha y hora `YYYY-MM-DD HH:mm` en hora local.
String formatDateTime(DateTime? date) {
  if (date == null) return '—';
  final d = date.toLocal();
  return '${formatIsoDate(d)} '
      '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';
}

/// Tiempo relativo compacto, en español: "ahora", "hace 5 min", "hace 3 d".
String relativeTime(DateTime? date) {
  if (date == null) return '—';
  final diff = DateTime.now().difference(date.toLocal());
  if (diff.isNegative || diff.inMinutes < 1) return 'ahora';
  if (diff.inMinutes < 60) return 'hace ${diff.inMinutes} min';
  if (diff.inHours < 24) return 'hace ${diff.inHours} h';
  if (diff.inDays < 7) return 'hace ${diff.inDays} d';
  if (diff.inDays < 30) return 'hace ${(diff.inDays / 7).floor()} sem';
  if (diff.inDays < 365) return 'hace ${(diff.inDays / 30).floor()} mes';
  return 'hace ${(diff.inDays / 365).floor()} a';
}

/// Etiqueta legible de un estado de ejecución de review.
String runStatusLabel(String? status) {
  return switch ((status ?? '').toLowerCase()) {
    'success' || 'completed' => 'Success',
    'error' || 'failed' => 'Error',
    'partial_error' => 'Partial error',
    'skipped' => 'Skipped',
    'in_progress' || 'running' || 'executing' => 'In progress',
    'pending' || 'queued' => 'Pending',
    'stopped_by_budget' => 'Stopped',
    'cancelled' => 'Cancelled',
    _ => status == null || status.isEmpty ? '—' : _titleCase(status),
  };
}

/// Etiqueta legible del estado propio del PR.
String prStateLabel(String? state) {
  return switch ((state ?? '').toLowerCase()) {
    'open' || 'opened' => 'Open',
    'merged' => 'Merged',
    'closed' => 'Closed',
    'unknown' || '' => '—',
    final other => _titleCase(other),
  };
}

/// Etiqueta legible de un issue.
String issueStatusLabel(String? status) {
  return switch ((status ?? '').toLowerCase()) {
    'open' => 'Open',
    'resolved' => 'Resolved',
    'dismissed' => 'Dismissed',
    'unknown' || '' => '—',
    final other => _titleCase(other),
  };
}

/// Severidad en mayúsculas (el web usa badges con la palabra completa).
String severityLabel(String? severity) {
  final s = (severity ?? 'medium').toLowerCase();
  return switch (s) {
    'critical' => 'Critical',
    'high' => 'High',
    'medium' => 'Medium',
    'low' => 'Low',
    _ => _titleCase(s),
  };
}

/// Modo de review del web: Balanced / Heavy / Ultra.
String reviewModeLabel(String? mode) {
  return switch ((mode ?? '').toLowerCase()) {
    'balanced' => 'Balanced',
    'heavy' => 'Heavy',
    'ultra' => 'Ultra',
    '' => '',
    final other => _titleCase(other),
  };
}

/// Nombre corto de un repositorio (`org/repo` → `repo`).
String shortRepo(String repository) {
  final parts = repository.split('/');
  return parts.isEmpty ? repository : parts.last;
}

/// Iniciales para avatares de autor/organización.
String initials(String? value) {
  final v = (value ?? '').trim();
  if (v.isEmpty) return '?';
  final parts = v.split(RegExp(r'[\s._/-]+')).where((p) => p.isNotEmpty);
  if (parts.isEmpty) return v[0].toUpperCase();
  if (parts.length == 1) {
    return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1)
        .toUpperCase();
  }
  return '${parts.first[0]}${parts.elementAt(1)[0]}'.toUpperCase();
}

/// Plural sencillo: `1 PR`, `3 PRs`.
String plural(int count, String singular, [String? pluralForm]) =>
    '$count ${count == 1 ? singular : (pluralForm ?? '${singular}s')}';

String _titleCase(String value) {
  if (value.isEmpty) return value;
  return value
      .replaceAll('_', ' ')
      .split(' ')
      .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}
