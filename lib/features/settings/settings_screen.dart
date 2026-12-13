import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/storage/session_controller.dart';
import '../../notifications/background_poll.dart';
import '../../notifications/notification_service.dart';
import '../../notifications/notification_settings.dart';
import '../../notifications/pr_snapshot_store.dart';

/// Ajustes: instancia, notificaciones nativas de PRs y cierre de sesión.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  NotificationSettings _settings = const NotificationSettings();
  List<String> _watchedRepos = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final settings = await NotificationSettingsStore(prefs).load();
    final repos = await PRSnapshotStore(prefs).repositories();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _watchedRepos = repos.toList()..sort();
      _loading = false;
    });
  }

  Future<void> _save(NotificationSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await NotificationSettingsStore(prefs).save(settings);
    setState(() => _settings = settings);
  }

  Future<void> _toggleEnabled(bool value) async {
    if (value) {
      final granted = await NotificationService.instance.requestPermission();
      if (!granted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Permiso de notificaciones denegado'),
            ),
          );
        }
        return;
      }
      // El scheduler puede fallar (iOS sin BGTaskScheduler, plataforma sin
      // soporte): informar y no persistir el estado (review Kody, PR #4).
      try {
        await schedulePolling(Duration(minutes: _settings.intervalMinutes));
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No se pudo programar el sondeo en background'),
            ),
          );
        }
        return;
      }
    } else {
      try {
        await cancelPolling();
      } catch (_) {
        // Cancelar falla solo en plataformas sin soporte: seguimos.
      }
    }
    await _save(_settings.copyWith(enabled: value));
    // Refresca "Repositorios vigilados": el snapshot puede haberse poblado
    // con el primer sondeo (review Kody, PR #4).
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            value
                ? 'Notificaciones activadas (sondeo cada '
                    '${_settings.intervalMinutes} min)'
                : 'Notificaciones desactivadas',
          ),
        ),
      );
    }
  }

  Future<void> _changeInterval(String minutes) async {
    final interval = int.parse(minutes);
    await _save(_settings.copyWith(intervalMinutes: interval));
    if (_settings.enabled) {
      try {
        await schedulePolling(Duration(minutes: interval));
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No se pudo reprogramar el sondeo'),
            ),
          );
        }
      }
    }
  }

  Future<void> _toggleRepoMute(String repo, bool watch) async {
    final muted = {..._settings.mutedRepos};
    if (watch) {
      muted.remove(repo);
    } else {
      muted.add(repo);
    }
    await _save(_settings.copyWith(mutedRepos: muted));
  }

  Future<void> _checkNow() async {
    final ok = await checkNow();
    // El sondeo puede haber poblado el snapshot: refresca la lista de repos.
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Comprobación completada'
                : 'No se pudo conectar con la instancia',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.dns_outlined),
                    title: const Text('Instancia'),
                    subtitle: Text(session.baseUrl ?? '—'),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Notificaciones',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: const Icon(Icons.notifications_outlined),
                        title: const Text('Alertas de Pull Requests'),
                        subtitle: const Text(
                          'PRs nuevos y cambios de estado, sondeo en '
                          'background',
                        ),
                        value: _settings.enabled,
                        onChanged: _toggleEnabled,
                      ),
                      if (_settings.enabled) ...[
                        ListTile(
                          leading: const Icon(Icons.timer_outlined),
                          title: const Text('Frecuencia de sondeo'),
                          trailing: DropdownButton<String>(
                            value: '${_settings.intervalMinutes}',
                            items: [
                              for (final entry
                                  in _settings.validIntervals.entries)
                                DropdownMenuItem(
                                  value: entry.key,
                                  child: Text(entry.value),
                                ),
                            ],
                            onChanged: (v) =>
                                v != null ? _changeInterval(v) : null,
                          ),
                        ),
                        if (_settings.intervalMinutes < 15)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: Text(
                              'Con la app abierta se sondea cada '
                              '${_settings.intervalMinutes} min. En segundo '
                              'plano Android limita las tareas periódicas a '
                              '15 min.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ListTile(
                          leading: const Icon(Icons.refresh),
                          title: const Text('Comprobar ahora'),
                          onTap: _checkNow,
                        ),
                      ],
                    ],
                  ),
                ),
                if (_settings.enabled && _watchedRepos.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Repositorios vigilados',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        for (final repo in _watchedRepos)
                          SwitchListTile(
                            dense: true,
                            title: Text(repo),
                            value: !_settings.mutedRepos.contains(repo),
                            onChanged: (watch) => _toggleRepoMute(repo, watch),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  'Organización',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.extension_outlined),
                    title: const Text('Proveedores LLM (BYOK)'),
                    subtitle: const Text(
                      'Config actual y prueba de claves de proveedores',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/byok'),
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.tune),
                    title: const Text('Configuración de review'),
                    subtitle: const Text('Modo y umbral de la organización'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/review-settings'),
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.rule_outlined),
                    title: const Text('Reglas de review'),
                    subtitle: const Text(
                      'Reglas activas y Biblioteca de Kody',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/rules'),
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.groups_outlined),
                    title: const Text('Equipos y repositorios'),
                    subtitle: const Text(
                      'Equipos de la organización y repos conectados',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/organization'),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.tonalIcon(
                  onPressed: () async {
                    await ref.read(sessionProvider.notifier).signOut();
                    if (context.mounted) context.go('/onboarding');
                  },
                  icon: const Icon(Icons.logout),
                  label: const Text('Cerrar sesión'),
                  style: FilledButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                ),
              ],
            ),
    );
  }
}
