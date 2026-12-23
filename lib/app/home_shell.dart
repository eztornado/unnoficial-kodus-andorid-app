import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers/kodus_providers.dart';
import '../core/storage/session_controller.dart';
import '../ui/kodus_colors.dart';
import '../ui/widgets/common.dart';

/// Shell principal de la app.
///
/// Replica la navegación del panel web: un rail de iconos a la izquierda que
/// se expande a una barra lateral completa (Producto · Code review ·
/// Organización). En pantallas estrechas el rail queda fijo y la barra
/// expandida se abre como capa sobre el contenido, igual que el sidebar
/// colapsable de Kodus.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  bool _expanded = false;

  static const _main = <_NavEntry>[
    _NavEntry(
      path: '/reviews',
      icon: Icons.rate_review_outlined,
      selectedIcon: Icons.rate_review,
      label: 'Reviews',
      matches: ['/reviews', '/pull-requests'],
    ),
    _NavEntry(
      path: '/',
      icon: Icons.space_dashboard_outlined,
      selectedIcon: Icons.space_dashboard,
      label: 'Cockpit',
      exact: true,
    ),
    _NavEntry(
      path: '/deep-scan',
      icon: Icons.shield_outlined,
      selectedIcon: Icons.shield,
      label: 'Deep scan',
      badge: 'ALPHA',
    ),
    _NavEntry(
      path: '/organization',
      icon: Icons.folder_copy_outlined,
      selectedIcon: Icons.folder_copy,
      label: 'Repositorios',
    ),
    _NavEntry(
      path: '/byok',
      icon: Icons.auto_awesome_outlined,
      selectedIcon: Icons.auto_awesome,
      label: 'AI providers',
    ),
  ];

  static const _codeReview = <_NavEntry>[
    _NavEntry(
      path: '/review-settings',
      icon: Icons.tune_outlined,
      selectedIcon: Icons.tune,
      label: 'General',
    ),
    _NavEntry(
      path: '/rules',
      icon: Icons.menu_book_outlined,
      selectedIcon: Icons.menu_book,
      label: 'Kody Rules',
    ),
    _NavEntry(
      path: '/issues',
      icon: Icons.bug_report_outlined,
      selectedIcon: Icons.bug_report,
      label: 'Issues',
    ),
  ];

  static const _organization = <_NavEntry>[
    _NavEntry(
      path: '/usage',
      icon: Icons.query_stats_outlined,
      selectedIcon: Icons.query_stats,
      label: 'Token usage',
    ),
    _NavEntry(
      path: '/settings',
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings,
      label: 'Settings',
      matches: ['/settings'],
    ),
  ];

  static const _all = [..._main, ..._codeReview, ..._organization];

  bool _isActive(_NavEntry entry) {
    final path = widget.location;
    if (entry.exact) return path == entry.path;
    final prefixes = entry.matches ?? [entry.path];
    return prefixes.any((p) => path == p || path.startsWith('$p/'));
  }

  _NavEntry? get _current {
    for (final entry in _all) {
      if (_isActive(entry)) return entry;
    }
    if (widget.location.startsWith('/pull-requests/detail')) {
      return _main.first;
    }
    return null;
  }

  void _go(String path) {
    if (MediaQuery.sizeOf(context).width < 1080) {
      setState(() => _expanded = false);
    }
    context.go(path);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final permanentExpanded = width >= 1080;
    final wide = width >= 760;
    final railWidth = 54.0;
    final sidebarWidth = wide ? 232.0 : 252.0;

    return Scaffold(
      backgroundColor: KodusColors.bg,
      body: SafeArea(
        child: Stack(
          children: [
            Row(
              children: [
                SizedBox(
                  width: permanentExpanded ? sidebarWidth : railWidth,
                  child: _Sidebar(
                    expanded: permanentExpanded,
                    collapsible: !permanentExpanded,
                    location: widget.location,
                    current: _current,
                    onNavigate: _go,
                    onToggle: () => setState(() => _expanded = !_expanded),
                  ),
                ),
                const VerticalDivider(width: 1, color: KodusColors.border),
                Expanded(
                  child: Column(
                    children: [
                      _TopBar(
                        current: _current?.label ?? 'Reviews',
                        onMenu: permanentExpanded
                            ? null
                            : () => setState(() => _expanded = !_expanded),
                      ),
                      Expanded(child: widget.child),
                    ],
                  ),
                ),
              ],
            ),
            if (!permanentExpanded && _expanded) ...[
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _expanded = false),
                  child: Container(color: Colors.black.withValues(alpha: 0.55)),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: sidebarWidth,
                child: Material(
                  color: KodusColors.cardLv1,
                  elevation: 16,
                  shadowColor: Colors.black,
                  child: _Sidebar(
                    expanded: true,
                    location: widget.location,
                    current: _current,
                    onNavigate: _go,
                    onToggle: () => setState(() => _expanded = false),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.current, this.onMenu});

  final String current;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final session = ref.watch(sessionProvider);
    final org = ref.watch(organizationNameProvider).value;
    final host = session.baseUrl == null
        ? null
        : Uri.tryParse(session.baseUrl!)?.host ?? session.baseUrl;
    final width = MediaQuery.sizeOf(context).width;

    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: KodusColors.bg,
        border: Border(bottom: BorderSide(color: KodusColors.border)),
      ),
      child: Row(
        children: [
          if (onMenu != null)
            IconButton(
              tooltip: 'Navegación',
              onPressed: onMenu,
              icon: const Icon(Icons.menu, size: 18),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            ),
          if (onMenu != null) const SizedBox(width: 2),
          Text(
            'KODUS',
            style: theme.textTheme.labelSmall?.copyWith(
              color: KodusColors.textDim,
              letterSpacing: 1.4,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right, size: 13, color: KodusColors.textDim),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              current,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: KodusColors.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (org != null && org.isNotEmpty && width >= 600) ...[
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: KodusColors.cardLv2,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: KodusColors.border),
                ),
                child: Text(
                  org,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: KodusColors.textSecondary,
                  ),
                ),
              ),
            ),
          ],
          const Spacer(),
          if (host != null && width >= 460)
            Tooltip(
              message: 'Instancia: ${session.baseUrl}',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: KodusColors.green,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 150),
                    child: Text(
                      host,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: KodusColors.textDim,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Notificaciones',
            onPressed: () => context.go('/settings'),
            icon: const Icon(Icons.notifications_none, size: 17),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar({
    required this.expanded,
    required this.location,
    required this.current,
    required this.onNavigate,
    required this.onToggle,
    this.collapsible = true,
  });

  final bool expanded;
  final bool collapsible;
  final String location;
  final _NavEntry? current;
  final ValueChanged<String> onNavigate;
  final VoidCallback onToggle;

  bool _active(_NavEntry entry) {
    if (entry.exact) return location == entry.path;
    final prefixes = entry.matches ?? [entry.path];
    return prefixes.any((p) => location == p || location.startsWith('$p/'));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final session = ref.watch(sessionProvider);
    final org = ref.watch(organizationNameProvider).value;

    return Column(
      children: [
        // Marca + workspace.
        Padding(
          padding: EdgeInsets.fromLTRB(expanded ? 12 : 0, 12, 8, 10),
          child: expanded
              ? Row(
                  children: [
                    const KodusBrand(iconSize: 24),
                    const Spacer(),
                    if (collapsible)
                      IconButton(
                        tooltip: 'Colapsar',
                        onPressed: onToggle,
                        icon: const Icon(
                          Icons.keyboard_double_arrow_left,
                          size: 16,
                        ),
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints.tightFor(
                          width: 28,
                          height: 28,
                        ),
                      ),
                  ],
                )
              : Center(
                  child: IconButton(
                    tooltip: 'Abrir navegación',
                    onPressed: onToggle,
                    icon: const Icon(Icons.keyboard_double_arrow_right, size: 18),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 34,
                      height: 34,
                    ),
                  ),
                ),
        ),
        if (expanded)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: KodusColors.cardLv2,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: KodusColors.border),
              ),
              child: Row(
                children: [
                  InitialsAvatar(name: org ?? 'Kodus', size: 22),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          org ?? 'Kodus',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Workspace',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: KodusColors.textDim,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: expanded ? 8 : 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (expanded) const _GroupLabel('Producto'),
                for (final entry in _HomeShellState._main)
                  _SidebarItem(
                    entry: entry,
                    active: _active(entry),
                    expanded: expanded,
                    onTap: () => onNavigate(entry.path),
                  ),
                const SizedBox(height: 8),
                if (expanded) const _GroupLabel('Code review'),
                if (!expanded) const _RailSeparator(),
                for (final entry in _HomeShellState._codeReview)
                  _SidebarItem(
                    entry: entry,
                    active: _active(entry),
                    expanded: expanded,
                    onTap: () => onNavigate(entry.path),
                  ),
                const SizedBox(height: 8),
                if (expanded) const _GroupLabel('Organización'),
                if (!expanded) const _RailSeparator(),
                for (final entry in _HomeShellState._organization)
                  _SidebarItem(
                    entry: entry,
                    active: _active(entry),
                    expanded: expanded,
                    onTap: () => onNavigate(entry.path),
                  ),
              ],
            ),
          ),
        ),
        // Estado de conexión (Settings ya vive en el grupo Organización).
        Container(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: KodusColors.border)),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: expanded ? 12 : 4,
            vertical: expanded ? 10 : 12,
          ),
          child: expanded
              ? Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: session.baseUrl == null
                            ? KodusColors.textDim
                            : KodusColors.green,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        session.baseUrl == null
                            ? 'Sin instancia'
                            : 'Instancia conectada',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: KodusColors.textDim,
                        ),
                      ),
                    ),
                  ],
                )
              : Center(
                  child: Tooltip(
                    message: session.baseUrl == null
                        ? 'Sin instancia'
                        : 'Instancia conectada',
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: session.baseUrl == null
                            ? KodusColors.textDim
                            : KodusColors.green,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.entry,
    required this.active,
    required this.expanded,
    required this.onTap,
  });

  final _NavEntry entry;
  final bool active;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = active ? entry.selectedIcon : entry.icon;
    final content = Material(
      color: active ? KodusColors.cardLv2 : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        splashFactory: NoSplash.splashFactory,
        hoverColor: KodusColors.cardLv2.withValues(alpha: 0.6),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: expanded ? 8 : 0,
            vertical: expanded ? 7 : 9,
          ),
          child: expanded
              ? Row(
                  children: [
                    Icon(
                      icon,
                      size: 16,
                      color: active ? KodusColors.accent : KodusColors.textDim,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        entry.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: active
                              ? KodusColors.text
                              : KodusColors.textSecondary,
                          fontWeight: active
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (entry.badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: KodusColors.orange.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          entry.badge!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: KodusColors.orange,
                            fontSize: 8,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                  ],
                )
              : Center(
                  child: Icon(
                    icon,
                    size: 19,
                    color: active ? KodusColors.accent : KodusColors.textDim,
                  ),
                ),
        ),
      ),
    );
    if (expanded) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 1),
        child: content,
      );
    }
    return Tooltip(
      message: entry.label,
      waitDuration: const Duration(milliseconds: 350),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 9),
        child: content,
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 5),
      child: Text(
        label.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: KodusColors.textDim,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          fontSize: 9.5,
        ),
      ),
    );
  }
}

class _RailSeparator extends StatelessWidget {
  const _RailSeparator();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      color: KodusColors.border,
    );
  }
}

class _NavEntry {
  const _NavEntry({
    required this.path,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.exact = false,
    this.matches,
    this.badge,
  });

  final String path;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool exact;
  final List<String>? matches;
  final String? badge;
}
