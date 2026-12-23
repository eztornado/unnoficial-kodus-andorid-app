import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/issue.dart';
import '../../core/storage/session_controller.dart';
import '../../ui/format.dart';
import '../../ui/kodus_colors.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/common.dart';
import '../../ui/widgets/filter_sheet.dart';

/// Issues detectados por Kody (`GET /issues`), con filtros de severidad y
/// estado (enums del backend: SeverityLevel = critical|high|medium|low;
/// IssueStatus = open|resolved|dismissed).
class IssuesScreen extends ConsumerStatefulWidget {
  const IssuesScreen({super.key});

  @override
  ConsumerState<IssuesScreen> createState() => _IssuesScreenState();
}

class _IssuesScreenState extends ConsumerState<IssuesScreen> {
  static const _all = '__all__';
  static const _severities = ['critical', 'high', 'medium', 'low'];
  static const _statuses = ['open', 'resolved', 'dismissed'];

  late Future<List<Issue>?> _issues;
  final _searchController = TextEditingController();
  String? _severity;
  String? _status;

  @override
  void initState() {
    super.initState();
    _issues = _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<Issue>?> _load() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return null;
    return api.fetchIssues(status: _status, severity: _severity);
  }

  Future<void> _refresh() async {
    setState(() => _issues = _load());
    await _issues.catchError((_) => null);
  }

  void _reload() => setState(() => _issues = _load());

  void _setFilter({String? severity, String? status}) {
    setState(() {
      _severity = severity;
      _status = status;
      _issues = _load();
    });
  }

  void _clearFilters() {
    _searchController.clear();
    _setFilter();
  }

  Future<void> _pickSeverity() async {
    final result = await showOptionSheet<String>(
      context: context,
      title: 'Severidad',
      subtitle: 'Filtra los issues por nivel de severidad',
      selected: _severity ?? _all,
      options: [
        const SheetOption(
          value: _all,
          label: 'Todas las severidades',
          icon: Icons.all_inclusive,
        ),
        for (final s in _severities)
          SheetOption(
            value: s,
            label: severityLabel(s),
            icon: Icons.report_outlined,
            color: KodusColors.severity(s),
          ),
      ],
    );
    if (result == null || !mounted) return;
    _setFilter(severity: result == _all ? null : result, status: _status);
  }

  Future<void> _pickStatus() async {
    final result = await showOptionSheet<String>(
      context: context,
      title: 'Estado',
      subtitle: 'Filtra por estado de resolución del issue',
      selected: _status ?? _all,
      options: [
        const SheetOption(
          value: _all,
          label: 'Cualquier estado',
          icon: Icons.all_inclusive,
        ),
        for (final s in _statuses)
          SheetOption(
            value: s,
            label: issueStatusLabel(s),
            icon: Icons.flag_outlined,
            color: KodusColors.issueStatus(s),
          ),
      ],
    );
    if (result == null || !mounted) return;
    _setFilter(severity: _severity, status: result == _all ? null : result);
  }

  @override
  Widget build(BuildContext context) {
    final hasFilters = _severity != null || _status != null;
    final query = _searchController.text.trim();

    return RefreshIndicator(
      color: KodusColors.accent,
      backgroundColor: KodusColors.cardLv2,
      onRefresh: _refresh,
      child: FutureBuilder<List<Issue>?>(
        future: _issues,
        builder: (context, snapshot) {
          final loaded = snapshot.data;
          final issues = loaded
              ?.where((issue) {
                if (query.isEmpty) return true;
                final haystack =
                    '${issue.title} ${issue.repository ?? ''} ${issue.filePath ?? ''} ${issue.label ?? ''}'
                        .toLowerCase();
                return haystack.contains(query.toLowerCase());
              })
              .toList();

          final activeChips = <Widget>[
            if (_severity != null)
              ActiveFilterChip(
                label: 'Severidad: ${severityLabel(_severity)}',
                onRemove: () => _setFilter(status: _status),
              ),
            if (_status != null)
              ActiveFilterChip(
                label: 'Estado: ${issueStatusLabel(_status)}',
                onRemove: () => _setFilter(severity: _severity),
              ),
            if (query.isNotEmpty)
              ActiveFilterChip(
                label: 'Búsqueda: $query',
                onRemove: () {
                  _searchController.clear();
                  setState(() {});
                },
              ),
          ];

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ScreenHeader(
                      eyebrow: 'Code review',
                      title: 'Issues',
                      count: issues == null ? null : '${issues.length}',
                      subtitle:
                          'Hallazgos de seguridad y calidad detectados por Kody en tus repositorios.',
                      actions: [
                        IconButton(
                          tooltip: 'Actualizar',
                          onPressed: _reload,
                          icon: const Icon(Icons.refresh, size: 18),
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints.tightFor(
                            width: 34,
                            height: 34,
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (issues != null && issues.isNotEmpty)
                            _IssueSummaryGrid(issues: issues),
                          if (issues != null && issues.isNotEmpty)
                            const SizedBox(height: 12),
                          TextField(
                            controller: _searchController,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText:
                                  'Buscar por título, repositorio o archivo…',
                              prefixIcon: const Icon(Icons.search, size: 17),
                              suffixIcon: _searchController.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Limpiar búsqueda',
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {});
                                      },
                                      icon: const Icon(Icons.close, size: 16),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              FilterButton(
                                label: _severity == null
                                    ? 'Severidad'
                                    : severityLabel(_severity),
                                icon: Icons.report_outlined,
                                active: _severity != null,
                                onTap: _pickSeverity,
                              ),
                              FilterButton(
                                label: _status == null
                                    ? 'Estado'
                                    : issueStatusLabel(_status),
                                icon: Icons.flag_outlined,
                                active: _status != null,
                                onTap: _pickStatus,
                              ),
                              if (hasFilters || query.isNotEmpty)
                                TextButton.icon(
                                  onPressed: _clearFilters,
                                  icon: const Icon(Icons.close, size: 14),
                                  label: const Text('Limpiar'),
                                ),
                            ],
                          ),
                          if (activeChips.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: activeChips,
                            ),
                          ],
                          const SizedBox(height: 12),
                          if (snapshot.connectionState ==
                                  ConnectionState.waiting &&
                              !snapshot.hasData)
                            const LoadingPanel(rows: 5)
                          else if (snapshot.hasError && !snapshot.hasData)
                            ErrorPanel(
                              message: 'No se pudieron cargar los issues',
                              detail: snapshot.error.toString(),
                              onRetry: _reload,
                            )
                          else if (snapshot.data == null)
                            const EmptyState(
                              icon: Icons.lock_outline,
                              title: 'Sin sesión configurada',
                              detail:
                                  'Conecta tu instancia para consultar los issues.',
                            )
                          else if (loaded!.isEmpty)
                            EmptyState(
                              icon: hasFilters || query.isNotEmpty
                                  ? Icons.filter_alt_off_outlined
                                  : Icons.verified_outlined,
                              title: hasFilters || query.isNotEmpty
                                  ? 'Sin issues con estos filtros'
                                  : 'Sin issues',
                              detail: hasFilters || query.isNotEmpty
                                  ? 'Prueba a ampliar la severidad, el estado o la búsqueda.'
                                  : 'Kody no ha detectado issues.\nCuando aparezcan, los verás aquí.',
                              actionLabel: hasFilters || query.isNotEmpty
                                  ? 'Limpiar filtros'
                                  : 'Actualizar',
                              onAction: hasFilters || query.isNotEmpty
                                  ? _clearFilters
                                  : _reload,
                            )
                          else if (issues!.isEmpty)
                            const EmptyState(
                              icon: Icons.search_off,
                              title: 'Sin coincidencias',
                              detail:
                                  'Ningún issue coincide con la búsqueda actual.',
                              compact: true,
                            )
                          else ...issues.map(
                            (issue) => Padding(
                              padding: const EdgeInsets.only(bottom: 7),
                              child: _IssueCard(issue: issue),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _IssueSummaryGrid extends StatelessWidget {
  const _IssueSummaryGrid({required this.issues});

  final List<Issue> issues;

  @override
  Widget build(BuildContext context) {
    int count(String severity) =>
        issues.where((i) => i.normalizedSeverity == severity).length;
    final open = issues.where((i) => (i.status ?? '').toLowerCase() == 'open').length;
    return ResponsiveGrid(
      minItemWidth: 110,
      maxColumns: 5,
      children: [
        StatCard(
          icon: Icons.bug_report_outlined,
          label: 'Total',
          value: '${issues.length}',
          detail: '$open abiertos',
          onTap: null,
        ),
        for (final severity in const ['critical', 'high', 'medium', 'low'])
          StatCard(
            icon: Icons.report_outlined,
            label: severityLabel(severity),
            value: '${count(severity)}',
            accent: KodusColors.severity(severity),
          ),
      ],
    );
  }
}

class _IssueCard extends StatelessWidget {
  const _IssueCard({required this.issue});

  final Issue issue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final severity = issue.normalizedSeverity;
    final color = KodusColors.severity(severity);
    final status = (issue.status ?? '').toLowerCase();

    return ExpandablePanel(
      leading: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Icon(Icons.bug_report_outlined, size: 16, color: color),
      ),
      title: Text(
        issue.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: KodusColors.text,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SeverityBadge(severity: severity, dense: true),
            if (status.isNotEmpty)
              StatusBadge(
                label: issueStatusLabel(status),
                color: KodusColors.issueStatus(status),
                dense: true,
              ),
            if (issue.label != null && issue.label!.isNotEmpty)
              MetaChip(icon: Icons.label_outline, label: issue.label!),
            if (issue.repository != null && issue.repository!.isNotEmpty)
              MetaChip(
                icon: Icons.folder_outlined,
                label: shortRepo(issue.repository!),
              ),
            if (issue.createdAt != null)
              MetaChip(
                icon: Icons.schedule_outlined,
                label: relativeTime(issue.createdAt),
              ),
          ],
        ),
      ),
      children: [
        if (issue.description != null && issue.description!.isNotEmpty) ...[
          Text(
            issue.description!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: KodusColors.textSecondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (issue.repository != null && issue.repository!.isNotEmpty)
          KeyValueRow(
            label: 'Repositorio',
            value: issue.repository!,
            icon: Icons.folder_outlined,
          ),
        if (issue.filePath != null && issue.filePath!.isNotEmpty)
          KeyValueRow(
            label: 'Archivo',
            value: issue.filePath!,
            icon: Icons.description_outlined,
            monospace: true,
          ),
        if (issue.status != null)
          KeyValueRow(
            label: 'Estado',
            value: issueStatusLabel(issue.status),
            icon: Icons.flag_outlined,
          ),
        if (issue.severity != null)
          KeyValueRow(
            label: 'Severidad',
            value: severityLabel(issue.severity),
            icon: Icons.report_outlined,
            valueColor: color,
          ),
        if (issue.createdAt != null)
          KeyValueRow(
            label: 'Detectado',
            value: formatDateTime(issue.createdAt),
            icon: Icons.schedule_outlined,
          ),
        if (issue.id != 'unknown') ...[
          const SizedBox(height: 4),
          Text(
            'ID · ${issue.id}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: KodusColors.textDim,
              fontFeatures: kTabularFigures,
            ),
          ),
        ],
      ],
    );
  }
}
