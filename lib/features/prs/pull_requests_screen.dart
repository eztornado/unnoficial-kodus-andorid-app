import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/session_controller.dart';
import 'pull_requests_controller.dart';

/// Listado de Pull Requests revisados por Kody en la instancia conectada.
class PullRequestsScreen extends ConsumerStatefulWidget {
  const PullRequestsScreen({super.key});

  @override
  ConsumerState<PullRequestsScreen> createState() =>
      _PullRequestsScreenState();
}

class _PullRequestsScreenState extends ConsumerState<PullRequestsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  void _reload() {
    ref
        .read(pullRequestsProvider.notifier)
        .load(ref.read(apiClientProvider));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(pullRequestsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Pull Requests')),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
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
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar'),
                ),
              ),
            ],
          ),
          data: (prs) {
            if (prs.isEmpty) {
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
              itemCount: prs.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final pr = prs[i];
                return ListTile(
                  leading: _StateChip(state: pr.state),
                  title: Text(
                    pr.title.isEmpty ? 'PR #${pr.number ?? pr.id}' : pr.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    pr.repository.isEmpty ? 'repositorio' : pr.repository,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: pr.updatedAt == null
                      ? null
                      : Text(
                          _shortDate(pr.updatedAt!),
                          style: theme.textTheme.bodySmall,
                        ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  String _shortDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
}

class _StateChip extends StatelessWidget {
  const _StateChip({required this.state});

  final String state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (color, label) = switch (state.toLowerCase()) {
      'open' || 'opened' => (Colors.green, 'ABIERTO'),
      'merged' => (Colors.indigo, 'MERGEADO'),
      'closed' => (Colors.red, 'CERRADO'),
      'changes_requested' || 'changesrequested' => (
        Colors.orange,
        'CAMBIOS',
      ),
      _ => (theme.colorScheme.onSurfaceVariant, state.toUpperCase()),
    };
    return Chip(
      visualDensity: VisualDensity.compact,
      backgroundColor: color.withValues(alpha: 0.15),
      side: BorderSide(color: color.withValues(alpha: 0.4)),
      label: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}
