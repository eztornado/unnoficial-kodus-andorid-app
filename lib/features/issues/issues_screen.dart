import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/issue.dart';
import '../../core/storage/session_controller.dart';

/// Listado de issues detectados por Kody (`GET /issues`), en modo lectura,
/// con filtros de severidad y estado (enums reales del backend:
/// SeverityLevel = critical|high|medium|low; IssueStatus =
/// open|resolved|dismissed).
class IssuesScreen extends ConsumerStatefulWidget {
  const IssuesScreen({super.key});

  @override
  ConsumerState<IssuesScreen> createState() => _IssuesScreenState();
}

class _IssuesScreenState extends ConsumerState<IssuesScreen> {
  late Future<List<Issue>?> _issues;
  String? _severity; // null = todas
  String? _status; // null = todos

  static const _severities = ['critical', 'high', 'medium', 'low'];
  static const _statuses = ['open', 'resolved', 'dismissed'];

  @override
  void initState() {
    super.initState();
    _issues = _load();
  }

  Future<List<Issue>?> _load() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return null;
    return api.fetchIssues(status: _status, severity: _severity);
  }

  void _reload() {
    setState(() => _issues = _load());
  }

  void _setFilter({String? severity, String? status}) {
    setState(() {
      _severity = severity;
      _status = status;
      _issues = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasFilters = _severity != null || _status != null;

    return Column(
      children: [
        // Filtros: severidad y estado como chips horizontales.
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              InputChip(
                avatar: Icon(
                  hasFilters ? Icons.filter_alt : Icons.filter_alt_off,
                  size: 16,
                ),
                label: Text(
                  hasFilters
                      ? 'Filtros: '
                          '${[?_severity, ?_status].join(', ')}'
                      : 'Sin filtros',
                ),
                onPressed: hasFilters ? () => _setFilter() : null,
              ),
              const SizedBox(width: 8),
              for (final s in _severities)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(s),
                    selected: _severity == s,
                    onSelected: (selected) =>
                        _setFilter(severity: selected ? s : null, status: _status),
                  ),
                ),
              const SizedBox(width: 8),
              for (final s in _statuses)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(s),
                    selected: _status == s,
                    onSelected: (selected) =>
                        _setFilter(severity: _severity, status: selected ? s : null),
                  ),
                ),
            ],
          ),
        ),
        if (hasFilters)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Los filtros consultan la API de la instancia',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => _reload(),
            child: FutureBuilder<List<Issue>?>(
              future: _issues,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return ListView(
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
                        'No se pudieron cargar los issues',
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        snapshot.error.toString(),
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
                  );
                }
                final issues = snapshot.data;
                if (issues == null) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 56,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Sin sesión configurada',
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  );
                }
                if (issues.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      Icon(
                        Icons.verified_outlined,
                        size: 56,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        hasFilters ? 'Sin issues con estos filtros' : 'Sin issues',
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Kody no ha detectado issues.\nCuando aparezcan, los verás aquí.',
                        style: theme.textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  );
                }
                return ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: issues.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) => _IssueTile(issue: issues[i]),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _IssueTile extends StatelessWidget {
  const _IssueTile({required this.issue});

  final Issue issue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (issue.normalizedSeverity) {
      'critical' => Colors.red,
      'high' => Colors.orange,
      'low' => Colors.blueGrey,
      _ => Colors.amber.shade700,
    };

    return ExpansionTile(
      shape: const Border(),
      leading: Icon(Icons.bug_report_outlined, color: color),
      title: Text(
        issue.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium,
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            Text(
              issue.normalizedSeverity.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (issue.label != null) ...[
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  issue.label!,
                  style: theme.textTheme.labelSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (issue.repository != null && issue.repository!.isNotEmpty)
                _MetaRow(
                  icon: Icons.folder_outlined,
                  text: issue.repository!,
                ),
              if (issue.filePath != null && issue.filePath!.isNotEmpty)
                _MetaRow(icon: Icons.description_outlined, text: issue.filePath!),
              if (issue.status != null)
                _MetaRow(icon: Icons.info_outline, text: 'Estado: ${issue.status}'),
              if (issue.description != null && issue.description!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(issue.description!, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 16, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
