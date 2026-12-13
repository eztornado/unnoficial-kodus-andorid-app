import 'package:shared_preferences/shared_preferences.dart';

/// Ajustes de notificaciones persistidos en `shared_preferences`.
class NotificationSettings {
  const NotificationSettings({
    this.enabled = false,
    this.intervalMinutes = 15,
    this.mutedRepos = const {},
  });

  final bool enabled;

  /// Intervalo de sondeo en minutos. En background Android limita las
  /// tareas periódicas a 15 min; el '1 min' se aplica con la app abierta
  /// (Timer en primer plano) y el trabajo periódico se satura al mínimo
  /// del sistema.
  final int intervalMinutes;

  /// Repositorios silenciados por el usuario.
  final Set<String> mutedRepos;

  NotificationSettings copyWith({
    bool? enabled,
    int? intervalMinutes,
    Set<String>? mutedRepos,
  }) => NotificationSettings(
    enabled: enabled ?? this.enabled,
    intervalMinutes: intervalMinutes ?? this.intervalMinutes,
    mutedRepos: mutedRepos ?? this.mutedRepos,
  );

  Map<String, String> get validIntervals => const {
    '1': '1 min',
    '15': '15 min',
    '30': '30 min',
    '60': '1 h',
    '240': '4 h',
  };
}

/// Acceso de lectura/escritura de [NotificationSettings].
class NotificationSettingsStore {
  NotificationSettingsStore(this._prefs);

  final SharedPreferences _prefs;

  static const _kEnabled = 'kodus.notif.enabled';
  static const _kInterval = 'kodus.notif.intervalMinutes';
  static const _kMuted = 'kodus.notif.mutedRepos';

  Future<NotificationSettings> load() async {
    final muted = _prefs.getStringList(_kMuted) ?? const <String>[];
    return NotificationSettings(
      enabled: _prefs.getBool(_kEnabled) ?? false,
      intervalMinutes: _prefs.getInt(_kInterval) ?? 15,
      mutedRepos: muted.toSet(),
    );
  }

  Future<void> save(NotificationSettings settings) async {
    await _prefs.setBool(_kEnabled, settings.enabled);
    await _prefs.setInt(_kInterval, settings.intervalMinutes);
    await _prefs.setStringList(_kMuted, settings.mutedRepos.toList());
  }
}
