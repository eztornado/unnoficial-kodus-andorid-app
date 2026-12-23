import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/storage/session_controller.dart';
import '../../notifications/background_poll.dart';
import '../../notifications/notification_service.dart';
import '../../notifications/notification_settings.dart';
import '../../notifications/pr_snapshot_store.dart';
import '../../ui/kodus_colors.dart';
import '../../ui/widgets/common.dart';

/// Ajustes: instancia, notificaciones nativas de reviews, accesos de
/// organización y cierre de sesión.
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

  Future<void> _signOut() async {
    await ref.read(sessionProvider.notifier).signOut();
    if (mounted) context.go('/onboarding');
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final theme = Theme.of(context);

    return RefreshIndicator(
      color: KodusColors.accent,
      backgroundColor: KodusColors.cardLv2,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ScreenHeader(
                  eyebrow: 'Organización',
                  title: 'Settings',
                  subtitle:
                      'Instancia conectada, notificaciones nativas de reviews, accesos de configuración y sesión.',
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _loading
                      ? const LoadingPanel(rows: 4)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _InstancePanel(session: session),
                            const SizedBox(height: 18),
                            const SectionHeader(
                              'Notificaciones',
                              subtitle:
                                  'Alertas nativas de reviews nuevas y cambios de estado',
                            ),
                            KPanel(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: _settings.enabled
                                              ? KodusColors.accentSoft
                                              : KodusColors.cardLv2,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          border: Border.all(
                                            color: _settings.enabled
                                                ? KodusColors.accent
                                                      .withValues(alpha: 0.3)
                                                : KodusColors.border,
                                          ),
                                        ),
                                        child: Icon(
                                          _settings.enabled
                                              ? Icons.notifications_active_outlined
                                              : Icons.notifications_none,
                                          size: 16,
                                          color: _settings.enabled
                                              ? KodusColors.accent
                                              : KodusColors.textDim,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Alertas de Reviews',
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                    color: KodusColors.text,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Reviews nuevas y cambios de estado, con sondeo en background.',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: KodusColors.textDim,
                                                    height: 1.35,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Switch(
                                        value: _settings.enabled,
                                        onChanged: _toggleEnabled,
                                      ),
                                    ],
                                  ),
                                  if (_settings.enabled) ...[
                                    const SizedBox(height: 10),
                                    const Divider(
                                      height: 1,
                                      color: KodusColors.border,
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.timer_outlined,
                                          size: 15,
                                          color: KodusColors.textDim,
                                        ),
                                        const SizedBox(width: 7),
                                        Expanded(
                                          child: Text(
                                            'Frecuencia de sondeo',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: KodusColors.text,
                                                ),
                                          ),
                                        ),
                                        DropdownButtonHideUnderline(
                                          child: DropdownButton<String>(
                                            value:
                                                '${_settings.intervalMinutes}',
                                            dropdownColor: KodusColors.cardLv2,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: KodusColors.text,
                                                ),
                                            items: [
                                              for (final entry
                                                  in _settings
                                                      .validIntervals
                                                      .entries)
                                                DropdownMenuItem(
                                                  value: entry.key,
                                                  child: Text(entry.value),
                                                ),
                                            ],
                                            onChanged: (v) => v != null
                                                ? _changeInterval(v)
                                                : null,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: OutlinedButton.icon(
                                        onPressed: _checkNow,
                                        icon: const Icon(
                                          Icons.refresh,
                                          size: 15,
                                        ),
                                        label: const Text('Comprobar ahora'),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (_settings.enabled &&
                                _watchedRepos.isNotEmpty) ...[
                              const SizedBox(height: 18),
                              const SectionHeader(
                                'Repositorios vigilados',
                                subtitle:
                                    'Desactiva un repositorio para silenciar sus alertas',
                              ),
                              KPanel(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 4,
                                ),
                                child: Column(
                                  children: [
                                    for (var i = 0; i < _watchedRepos.length; i++)
                                      Column(
                                        children: [
                                          if (i > 0)
                                            const Divider(
                                              height: 1,
                                              color: KodusColors.border,
                                            ),
                                          Row(
                                            children: [
                                              const Icon(
                                                Icons.folder_outlined,
                                                size: 15,
                                                color: KodusColors.textDim,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  _watchedRepos[i],
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color:
                                                            KodusColors.text,
                                                      ),
                                                ),
                                              ),
                                              Switch(
                                                value: !_settings.mutedRepos
                                                    .contains(_watchedRepos[i]),
                                                onChanged: (watch) =>
                                                    _toggleRepoMute(
                                                      _watchedRepos[i],
                                                      watch,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),
                            const SectionHeader(
                              'Organización y configuración',
                            ),
                            KPanel(
                              padding: EdgeInsets.zero,
                              clip: true,
                              child: Column(
                                children: [
                                  _NavRow(
                                    icon: Icons.auto_awesome_outlined,
                                    title: 'AI providers (BYOK)',
                                    subtitle:
                                        'Configuración actual y prueba de claves de proveedores',
                                    onTap: () => context.push('/byok'),
                                  ),
                                  const Divider(
                                    height: 1,
                                    color: KodusColors.border,
                                  ),
                                  _NavRow(
                                    icon: Icons.tune,
                                    title: 'Configuración de review',
                                    subtitle:
                                        'Modo y umbral de la organización',
                                    onTap: () => context.push('/review-settings'),
                                  ),
                                  const Divider(
                                    height: 1,
                                    color: KodusColors.border,
                                  ),
                                  _NavRow(
                                    icon: Icons.rule_outlined,
                                    title: 'Kody Rules',
                                    subtitle:
                                        'Reglas activas y Biblioteca de Kody',
                                    onTap: () => context.push('/rules'),
                                  ),
                                  const Divider(
                                    height: 1,
                                    color: KodusColors.border,
                                  ),
                                  _NavRow(
                                    icon: Icons.folder_copy_outlined,
                                    title: 'Repositorios',
                                    subtitle:
                                        'Equipos de la organización y repos conectados',
                                    onTap: () => context.push('/organization'),
                                  ),
                                  const Divider(
                                    height: 1,
                                    color: KodusColors.border,
                                  ),
                                  _NavRow(
                                    icon: Icons.query_stats_outlined,
                                    title: 'Token usage',
                                    subtitle:
                                        'Consumo de tokens y coste por modelo',
                                    onTap: () => context.push('/usage'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            const SectionHeader('Sesión'),
                            KPanel(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Cerrar sesión',
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                color: KodusColors.text,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Se borrarán las credenciales guardadas en este dispositivo.',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: KodusColors.textDim,
                                                height: 1.35,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  OutlinedButton.icon(
                                    onPressed: _signOut,
                                    icon: const Icon(Icons.logout, size: 15),
                                    label: const Text('Salir'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: KodusColors.red,
                                      side: BorderSide(
                                        color: KodusColors.red.withValues(
                                          alpha: 0.4,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InstancePanel extends StatelessWidget {
  const _InstancePanel({required this.session});

  final SessionState session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connected = session.isAuthenticated;
    return KPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: connected
                      ? KodusColors.green.withValues(alpha: 0.12)
                      : KodusColors.cardLv2,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: connected
                        ? KodusColors.green.withValues(alpha: 0.3)
                        : KodusColors.border,
                  ),
                ),
                child: Icon(
                  Icons.dns_outlined,
                  size: 17,
                  color: connected ? KodusColors.green : KodusColors.textDim,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Instancia',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: KodusColors.textDim,
                        letterSpacing: 1.0,
                        fontWeight: FontWeight.w700,
                        fontSize: 9.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      session.baseUrl ?? 'Sin instancia configurada',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: KodusColors.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(
                label: connected ? 'Conectada' : 'Sin conexión',
                color: connected ? KodusColors.green : KodusColors.red,
                dense: true,
              ),
            ],
          ),
          if (session.apiBaseUrl != null &&
              session.apiBaseUrl != session.baseUrl) ...[
            const SizedBox(height: 10),
            const Divider(height: 1, color: KodusColors.border),
            const SizedBox(height: 10),
            KeyValueRow(
              label: 'API',
              value: session.apiBaseUrl!,
              icon: Icons.api_outlined,
              monospace: true,
            ),
          ],
          if (session.organizationId != null) ...[
            const SizedBox(height: 6),
            KeyValueRow(
              label: 'Organización',
              value: session.organizationId!,
              icon: Icons.business_outlined,
              monospace: true,
            ),
          ],
        ],
      ),
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        hoverColor: KodusColors.cardLv2.withValues(alpha: 0.5),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Icon(icon, size: 17, color: KodusColors.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: KodusColors.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: KodusColors.textDim,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: KodusColors.textDim,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
