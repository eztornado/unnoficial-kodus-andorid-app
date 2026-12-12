import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/pull_request.dart';
import '../../core/storage/session_controller.dart';
import '../deepscan/deep_scan_screen.dart';
import '../issues/issues_screen.dart';
import 'pull_request_detail_screen.dart';
import 'pull_requests_controller.dart';

/// Sección de calidad: Pull Requests revisados por Kody e Issues detectados.
class PullRequestsScreen extends ConsumerStatefulWidget {
  const PullRequestsScreen({super.key});

  @override
  ConsumerState<PullRequestsScreen> createState() => _PullRequestsScreenState();
}

class _PullRequestsScreenState extends ConsumerState<PullRequestsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  void _reload() {
    final api = ref.read(apiClientProvider);
    ref.read(pullRequestsProvider.notifier).load(api);
    ref.read(pullRequestStatsProvider.notifier).load(api);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Calidad'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'PRs'),
              Tab(text: 'Issues'),
              Tab(text: 'Deep Scan'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _PullRequestsView(onReload: _reload),
            const IssuesScreen(),
            const DeepScanScreen(),
          ],
        ),
      ),
    );
  }
}

/// Listado de PRs revisados por Kody, replicando la estructura del panel
/// web: chips de stats, buscador y tarjetas PR/reviews/sugerencias/status.
class _PullRequestsView extends ConsumerStatefulWidget {
  const _PullRequestsView({required this.onReload});

  final VoidCallback onReload;

  @override
  ConsumerState<_PullRequestsView> createState() => _PullRequestsViewState();
}

class _PullRequestsViewState extends ConsumerState<_PullRequestsView> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(pullRequestsProvider);
    final stats = ref.watch(pullRequestStatsProvider);
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () async => widget.onReload(),
      child: Column(
        children: [
          // Chips de stats: Reviewed today / Needs attention / errores…
          stats.when(
            loading: () => const SizedBox(height: 8),
            error: (_, _) => const SizedBox(height: 8),
            data: (s) => SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                children: [
                  _StatChip(
                    label: 'Revisados hoy',
                    count: s.reviewedToday,
                    color: Colors.green.shade700,
                  ),
                  _StatChip(
                    label: 'Necesitan atención',
                    count: s.needsAttention,
                    color: Colors.orange.shade800,
                  ),
                  _StatChip(
                    label: 'Errores hoy',
                    count: s.erroredToday,
                    color: theme.colorScheme.error,
                  ),
                  _StatChip(
                    label: 'En espera',
                    count: s.awaitingReview,
                    color: Colors.blue.shade700,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: TextField(
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search),
                hintText: 'Buscar por título, repo o número…',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _query = value.trim()),
            ),
          ),
          Expanded(child: _buildList(theme)),
        ],
      ),
    );
  }

  Widget _buildList(ThemeData theme) {
    final state = ref.watch(pullRequestsProvider);

    return RefreshIndicator(
      onRefresh: () async => widget.onReload(),
      child: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 56,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'No se pudieron cargar los PRs',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              error.toString(),
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Center(
              child: FilledButton.icon(
                onPressed: widget.onReload,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ),
          ],
        ),
        data: (prs) {
          final filtered = _filter(prs);
          if (filtered.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              children: [
                Icon(
                  Icons.inbox_outlined,
                  size: 56,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 16),
                Text(
                  'Sin Pull Requests todavía',
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Cuando Kody revise PRs en tu instancia,\naparecerán aquí.',
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              ],
            );
          }
          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) =>
                _PrCard(pr: filtered[i], onOpen: () => _openDetail(context, filtered[i])),
          );
        },
      ),
    );
  }

  List<PullRequest> _filter(List<PullRequest> prs) {
    if (_query.isEmpty) {
      final sorted = [...prs];
      // El panel ordena por más reciente primero.
      sorted.sort((a, b) {
        final aDate = a.openedAt ?? a.updatedAt;
        final bDate = b.openedAt ?? b.updatedAt;
        if (aDate == null && bDate == null) return 0;
        if (aDate == null) return 1;
        if (bDate == null) return -1;
        return bDate.compareTo(aDate);
      });
      return sorted;
    }
    final q = _query.toLowerCase();
    return prs.where((pr) {
      final number = pr.number?.toString() ?? '';
      return pr.title.toLowerCase().contains(q) ||
          pr.repository.toLowerCase().contains(q) ||
          number.contains(q);
    }).toList();
  }

  void _openDetail(BuildContext context, PullRequest pr) {
    final uri = PullRequestRef(
      id: pr.id,
      number: pr.number,
      title: pr.title,
      repository: pr.repository,
      state: pr.state,
      url: pr.url,
      repositoryId: pr.repositoryId,
    ).toUri();
    context.go(uri.toString());
  }
}

/// Tarjeta de PR con la estructura del panel web:
/// PULL REQUEST (#n + título · repo · rama · modo) +
/// REVIEWS (💬 · tiempo) + SUGGESTIONS (✓/⚠) + STATUS (badge).
class _PrCard extends StatelessWidget {
  const _PrCard({required this.pr, required this.onOpen});

  final PullRequest pr;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // PULL REQUEST: #n + título.
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '#${pr.number ?? '?'}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      pr.title.isEmpty ? '(sin título)' : pr.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              // Repo · rama · modo · opened hace X.
              Row(
                children: [
                  Icon(
                    Icons.folder_outlined,
                    size: 14,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      pr.repository,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  if (pr.headBranchRef != null) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.call_split,
                      size: 14,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        pr.headBranchRef!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                  if (pr.reviewMode != null) ...[
                    const SizedBox(width: 6),
                    _ModeChip(label: pr.reviewMode!),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              // REVIEWS + SUGGESTIONS + STATUS.
              Row(
                children: [
                  Icon(
                    Icons.forum_outlined,
                    size: 14,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${pr.reviewsCount ?? 0}',
                    style: theme.textTheme.labelMedium,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _relativeTime(pr.updatedAt ?? pr.openedAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  _CountBadge(
                    icon: Icons.check,
                    count: pr.suggestionsSent ?? 0,
                    color: Colors.green.shade700,
                  ),
                  const SizedBox(width: 6),
                  _CountBadge(
                    icon: Icons.warning_amber_rounded,
                    count: pr.suggestionsUnresolved ?? 0,
                    color: Colors.red.shade700,
                  ),
                  const SizedBox(width: 8),
                  _StatusBadge(pr: pr),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chip de modo de review (Balanced / Deep scan…), como el del panel.
class _ModeChip extends StatelessWidget {
  const _ModeChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label.isEmpty ? 'balanced' : label,
        style: Theme.of(context).textTheme.labelSmall,
      ),
    );
  }
}

/// Contador pequeño con icono (sugerencias ✓/⚠ del panel).
class _CountBadge extends StatelessWidget {
  const _CountBadge({
    required this.icon,
    required this.count,
    required this.color,
  });

  final IconData icon;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 2),
        Text(
          '$count',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}

/// Badge de estado del PR: Merged (ámbar), Success (verde), In Progress
/// (azul), Failed (rojo), Open (superficie) — como la columna STATUS.
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.pr});

  final PullRequest pr;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final runStatus = (pr.runStatus ?? '').toLowerCase();

    String label;
    Color color;
    if (pr.state == 'merged') {
      label = 'Merged';
      color = Colors.amber.shade800;
    } else if (runStatus.contains('success') ||
        runStatus.contains('completed')) {
      label = 'Success';
      color = Colors.green.shade700;
    } else if (runStatus.contains('progress') ||
        runStatus.contains('executing') ||
        runStatus.contains('running')) {
      label = 'In Progress';
      color = Colors.blue.shade700;
    } else if (runStatus.contains('error') || runStatus.contains('fail')) {
      label = 'Failed';
      color = theme.colorScheme.error;
    } else if (pr.state == 'open') {
      label = 'Open';
      color = theme.colorScheme.onSurfaceVariant;
    } else {
      label = pr.state == 'unknown' ? (runStatus.isEmpty ? '—' : runStatus) : pr.state;
      color = theme.colorScheme.onSurfaceVariant;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// Chip de estadística del panel (Reviewed today / Needs attention…).
class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(color: color),
          ),
          const SizedBox(width: 6),
          Text(
            '$count',
            style: theme.textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tiempo relativo estilo "opened hace X" del panel web.
String _relativeTime(DateTime? d) {
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'ahora';
  if (diff.inMinutes < 60) return 'hace ${diff.inMinutes} min';
  if (diff.inHours < 24) return 'hace ${diff.inHours} h';
  return 'hace ${diff.inDays} d';
}
