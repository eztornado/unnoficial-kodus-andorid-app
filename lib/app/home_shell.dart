import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notifications/background_poll.dart';
import '../notifications/notification_settings.dart';

/// Shell con barra de navegación inferior para las secciones principales.
///
/// Además aloja el sondeo en PRIMER PLANO: Android limita WorkManager a
/// 15 min en background, así que con la app abierta las notificaciones se
/// revisan con el intervalo configurado (mínimo 1 min) mediante un Timer
/// local (petición: "revisarse mínimo cada 1 minuto").
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.location, required this.child});

  /// Ubicación actual del router, para resaltar la pestaña activa.
  final String location;
  final Widget child;

  static const _destinations = [
    (
      path: '/',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
      label: 'Cockpit',
    ),
    (
      path: '/pull-requests',
      icon: Icons.merge_outlined,
      selectedIcon: Icons.merge,
      label: 'PRs',
    ),
    (
      path: '/usage',
      icon: Icons.query_stats_outlined,
      selectedIcon: Icons.query_stats,
      label: 'Uso',
    ),
    (
      path: '/settings',
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings,
      label: 'Ajustes',
    ),
  ];

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  Timer? _pollTimer;
  int _pollIntervalMinutes = 15;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restartForegroundPolling();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Al volver al primer plano: relee ajustes (por si cambió el intervalo
    // o se desactivaron las notificaciones) y sondea inmediatamente.
    if (state == AppLifecycleState.resumed) {
      _restartForegroundPolling(pollNow: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    super.dispose();
  }

  /// Configura el Timer con el intervalo de los ajustes (si las
  /// notificaciones están activas). Con [pollNow] hace un sondeo inmediato.
  Future<void> _restartForegroundPolling({bool pollNow = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final settings = await NotificationSettingsStore(prefs).load();
      if (!mounted) return;
      if (!settings.enabled) {
        _pollTimer?.cancel();
        return;
      }
      final interval = settings.intervalMinutes.clamp(1, 240);
      _pollIntervalMinutes = interval;
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(
        Duration(minutes: interval),
        (_) => unawaited(_pollIfEnabled()),
      );
      if (pollNow) unawaited(_pollIfEnabled());
    } catch (_) {
      // Sin ajustes legibles: no se sondea en primer plano.
    }
  }

  Future<void> _pollIfEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final settings = await NotificationSettingsStore(prefs).load();
      if (!settings.enabled) {
        _pollTimer?.cancel();
        return;
      }
      // Si el usuario cambió el intervalo, se reprograma.
      if (settings.intervalMinutes != _pollIntervalMinutes) {
        await _restartForegroundPolling();
        return;
      }
      await pollAndNotify();
    } catch (_) {
      // pollAndNotify gestiona sus propios errores.
    }
  }

  @override
  Widget build(BuildContext context) {
    final index = HomeShell._destinations.indexWhere(
      (d) => widget.location == d.path,
    );
    return Scaffold(
      body: widget.child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index < 0 ? 0 : index,
        onDestinationSelected: (i) =>
            context.go(HomeShell._destinations[i].path),
        destinations: [
          for (final d in HomeShell._destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selectedIcon),
              label: d.label,
            ),
        ],
      ),
    );
  }
}
