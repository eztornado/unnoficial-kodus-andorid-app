import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

/// Shell con barra de navegación inferior para las secciones principales.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.location, required this.child});

  /// Ubicación actual del router, para resaltar la pestaña activa.
  final String location;
  final Widget child;

  static const _destinations = [
    (path: '/', icon: Icons.dashboard_outlined, selectedIcon: Icons.dashboard, label: 'Cockpit'),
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
  Widget build(BuildContext context) {
    final index = _destinations.indexWhere((d) => location == d.path);
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index < 0 ? 0 : index,
        onDestinationSelected: (i) => context.go(_destinations[i].path),
        destinations: [
          for (final d in _destinations)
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
