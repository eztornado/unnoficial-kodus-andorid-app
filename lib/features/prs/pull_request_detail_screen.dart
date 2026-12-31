import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/pull_request.dart';
import '../../core/models/suggestion.dart';
import '../../core/storage/session_controller.dart';
import '../../ui/format.dart';
import '../../ui/theme.dart';
import '../../ui/kodus_colors.dart';
import '../../ui/widgets/common.dart';
import '../../ui/widgets/filter_sheet.dart';

/// Referencia a un PR para deep-links: parámetros de query de la ruta
/// `/pull-requests/detail`.
class PullRequestRef {
  const PullRequestRef({
    required this.id,
    this.number,
    this.title = '',
    this.repository = '',
    this.state = 'unknown',
    this.url,
    this.repositoryId,
  });

  final String id;
  final int? number;
  final String title;
  final String repository;
  final String state;
  final String? url;

  /// Id interno del repositorio en Kodus (para fetchSuggestions).
  final String? repositoryId;

  /// Construye la referencia a partir de una ejecución de review.
  factory PullRequestRef.fromPullRequest(PullRequest pr) => PullRequestRef(
    id: pr.id,
    number: pr.number,
    title: pr.title,
    repository: pr.repository,
    state: pr.state,
    url: pr.url,
    repositoryId: pr.repositoryId,
  );

  /// ¿Hay suficiente información para pedir sugerencias?
  bool get identifiable =>
      (url != null && url!.isNotEmpty) ||
      (repositoryId != null && repositoryId!.isNotEmpty && number != null);

  /// ¿Hay URL externa segura para abrir el PR en el proveedor
  /// (GitHub/GitLab…)? Comparte la condición con el lanzamiento para que
  /// el botón no aparezca cuando el esquema no es abrible (review Kody,
  /// PR #28).
  bool get hasExternalUrl => isSafeExternalUrl(url);

  /// Solo http/https son URLs externas abribles: esquemas arbitrarios
  /// (javascript:, file:, …) procedentes del backend no deben abrir
  /// handlers no previstos (review Kody, PR #28).
  static bool isSafeExternalUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    final uri = Uri.tryParse(url);
    return uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
  }

  /// Construye la URI de detalle para un PR (listado o notificación).
  Uri toUri() => Uri(
    path: '/pull-requests/detail',
    queryParameters: {
      'id': id,
      if (number != null) 'number': '$number',
      if (title.isNotEmpty) 'title': title,
      if (repository.isNotEmpty) 'repository': repository,
      if (state.isNotEmpty && state != 'unknown') 'state': state,
      if (url != null && url!.isNotEmpty) 'url': url!,
      if (repositoryId != null && repositoryId!.isNotEmpty)
        'repositoryId': repositoryId!,
    },
  );

  factory PullRequestRef.fromQuery(Map<String, String> query) {
    return PullRequestRef(
      id: query['id'] ?? 'unknown',
      number: int.tryParse(query['number'] ?? ''),
      title: query['title'] ?? '',
      repository: query['repository'] ?? '',
      state: query['state'] ?? 'unknown',
      url: query['url'],
      repositoryId: query['repositoryId'],
    );
  }
}

/// Resultado de la carga de sugerencias, con estados diferenciados para
/// que la UI decida si ofrece reintento (error transitorio) o no
/// (PR no identificable, sin sesión).
class _LoadOutcome {
  const _LoadOutcome.data(this.suggestions)
    : error = null,
      unidentifiable = false,
      noSession = false;

  const _LoadOutcome.failure(this.error)
    : suggestions = null,
      unidentifiable = false,
      noSession = false;

  const _LoadOutcome.unidentifiable()
    : suggestions = null,
      error = null,
      unidentifiable = true,
      noSession = false;

  const _LoadOutcome.noSession()
    : suggestions = null,
      error = null,
      unidentifiable = false,
      noSession = true;

  final PRSuggestions? suggestions;
  final Object? error;
  final bool unidentifiable;
  final bool noSession;
}

const _tabOverview = 'overview';
const _tabRuns = 'runs';
const _tabSuggestions = 'suggestions';

/// Detalle de una review: Overview (metadatos, decisión, timeline), Runs
/// (historial de ejecuciones) y Suggestions (agrupadas por fichero).
class PullRequestDetailScreen extends ConsumerStatefulWidget {
  const PullRequestDetailScreen({super.key, required this.ref});

  final PullRequestRef ref;

  @override
  ConsumerState<PullRequestDetailScreen> createState() =>
      _PullRequestDetailScreenState();
}

class _PullRequestDetailScreenState
    extends ConsumerState<PullRequestDetailScreen> {
  late Future<_LoadOutcome> _suggestions;
  Future<List<PullRequest>>? _runs;
  String _tab = _tabOverview;
  String? _severityFilter;

  @override
  void initState() {
    super.initState();
    _suggestions = _loadSuggestions();
    _runs = _startRunsLoad();
  }

  PullRequestRef get _ref => widget.ref;

  /// Abre el PR en el proveedor (GitHub/GitLab…) en el navegador.
  Future<void> _openInProvider() async {
    final url = _ref.url;
    if (url == null || url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (!PullRequestRef.isSafeExternalUrl(url) || uri == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('URL de la review no disponible')),
        );
      }
      return;
    }
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el enlace')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el enlace')),
        );
      }
    }
  }

  Future<_LoadOutcome> _loadSuggestions() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return const _LoadOutcome.noSession();
    if (!_ref.identifiable) {
      return const _LoadOutcome.unidentifiable();
    }
    try {
      final suggestions = await api.fetchSuggestions(
        prUrl: _ref.url,
        repositoryId: _ref.repositoryId,
        prNumber: _ref.number,
      );
      return _LoadOutcome.data(suggestions);
    } catch (e) {
      return _LoadOutcome.failure(e);
    }
  }

  Future<List<PullRequest>>? _startRunsLoad() {
    final api = ref.read(apiClientProvider);
    final repositoryId = _ref.repositoryId;
    final number = _ref.number;
    if (api == null ||
        repositoryId == null ||
        repositoryId.isEmpty ||
        number == null) {
      return null;
    }
    return api.fetchPullRequestRuns(
      repositoryId: repositoryId,
      prNumber: number,
    );
  }

  Future<void> _refresh() async {
    final suggestions = _loadSuggestions();
    final runs = _startRunsLoad();
    setState(() {
      _suggestions = suggestions;
      _runs = runs;
    });
    await suggestions.then<void>((_) {});
    if (runs != null) {
      await runs.then<void>((_) {}).catchError((_) {});
    }
  }

  void _reload() => setState(() {
    _suggestions = _loadSuggestions();
    _runs = _startRunsLoad();
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final repoLabel = _ref.repository.isEmpty
        ? 'Repositorio'
        : shortRepo(_ref.repository);
    const tabs = [
      SegmentOption(value: _tabOverview, label: 'Overview', icon: Icons.article_outlined),
      SegmentOption(value: _tabRuns, label: 'Runs', icon: Icons.history),
      SegmentOption(
        value: _tabSuggestions,
        label: 'Suggestions',
        icon: Icons.mark_chat_read_outlined,
      ),
    ];

    return RefreshIndicator(
      color: KodusColors.accent,
      backgroundColor: KodusColors.cardLv2,
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          ContentWidth(
            maxWidth: 1040,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ScreenHeader(
                  padding: const EdgeInsets.fromLTRB(12, 14, 16, 10),
                  leading: IconButton(
                    tooltip: 'Volver a Reviews',
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/reviews');
                      }
                    },
                    icon: const Icon(Icons.arrow_back, size: 18),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 34,
                      height: 34,
                    ),
                  ),
                  eyebrow: 'Code review · $repoLabel',
                  title: _ref.title.isEmpty
                      ? 'PR #${_ref.number ?? _ref.id}'
                      : _ref.title,
                  subtitle: [
                    if (_ref.repository.isNotEmpty) _ref.repository,
                    if (_ref.number != null) '#${_ref.number}',
                  ].join(' · '),
                  actions: [
                    if (_ref.hasExternalUrl)
                      OutlinedButton.icon(
                        onPressed: _openInProvider,
                        icon: const Icon(Icons.open_in_new, size: 14),
                        label: const Text('Abrir en proveedor'),
                      ),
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
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (_ref.state != 'unknown')
                            StatusBadge(
                              label: prStateLabel(_ref.state),
                              color: KodusColors.status(_ref.state),
                            ),
                          const StatusBadge(
                            label: 'Review',
                            color: KodusColors.accent,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SegmentedControl<String>(
                          options: tabs,
                          selected: _tab,
                          onChanged: (value) => setState(() => _tab = value),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_tab == _tabOverview)
                        _OverviewTab(
                          ref: _ref,
                          runs: _runs,
                          suggestions: _suggestions,
                          onRetryRuns: () => setState(() => _runs = _startRunsLoad()),
                          onOpenSuggestions: () =>
                              setState(() => _tab = _tabSuggestions),
                          onOpenRuns: () => setState(() => _tab = _tabRuns),
                        )
                      else if (_tab == _tabRuns)
                        _RunsTab(
                          runs: _runs,
                          ref: _ref,
                          onRetry: () => setState(() => _runs = _startRunsLoad()),
                        )
                      else
                        _SuggestionsTab(
                          suggestions: _suggestions,
                          severityFilter: _severityFilter,
                          onSeverityChanged: (value) =>
                              setState(() => _severityFilter = value),
                          onRetry: () => setState(
                            () => _suggestions = _loadSuggestions(),
                          ),
                        ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Icon(
                            Icons.info_outline,
                            size: 13,
                            color: KodusColors.textDim,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Los datos se cargan en directo desde tu instancia de Kodus.',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: KodusColors.textDim,
                              ),
                            ),
                          ),
                        ],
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

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({
    required this.ref,
    required this.runs,
    required this.suggestions,
    required this.onRetryRuns,
    required this.onOpenSuggestions,
    required this.onOpenRuns,
  });

  final PullRequestRef ref;
  final Future<List<PullRequest>>? runs;
  final Future<_LoadOutcome> suggestions;
  final VoidCallback onRetryRuns;
  final VoidCallback onOpenSuggestions;
  final VoidCallback onOpenRuns;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FutureBuilder<List<PullRequest>>(
          future: runs,
          builder: (context, snapshot) {
            final active = _latest(snapshot.data);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SummaryPanel(ref: ref, latest: active, runsCount: snapshot.data?.length),
                const SizedBox(height: 10),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const LoadingPanel(rows: 2)
                else if (snapshot.hasError)
                  ErrorPanel(
                    message: 'No se pudo cargar el historial de runs',
                    detail: snapshot.error.toString(),
                    onRetry: onRetryRuns,
                    compact: true,
                  ),
                if (active != null) ...[
                  _ApprovalPanel(pr: active),
                  const SizedBox(height: 10),
                  _RunTimelinePanel(pr: active, onOpenRuns: onOpenRuns),
                ],
                const SizedBox(height: 10),
                _SuggestionsSummaryPanel(
                  suggestions: suggestions,
                  onOpenSuggestions: onOpenSuggestions,
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  PullRequest? _latest(List<PullRequest>? list) {
    if (list == null || list.isEmpty) return null;
    final sorted = [...list]..sort(
      (a, b) => (b.activityAt ?? DateTime(1970)).compareTo(
        a.activityAt ?? DateTime(1970),
      ),
    );
    return sorted.first;
  }
}

class _SummaryPanel extends StatelessWidget {
  const _SummaryPanel({required this.ref, this.latest, this.runsCount});

  final PullRequestRef ref;
  final PullRequest? latest;
  final int? runsCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pr = latest;
    final repo = (pr?.repository.isNotEmpty == true)
        ? pr!.repository
        : ref.repository;
    final author = pr?.author;
    final branches = [
      if (pr?.baseBranchRef != null && pr!.baseBranchRef!.isNotEmpty)
        pr.baseBranchRef!,
      if (pr?.headBranchRef != null && pr!.headBranchRef!.isNotEmpty)
        pr.headBranchRef!,
    ].join(' ← ');

    return KPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Builder(
            builder: (context) {
              final count = runsCount;
              return SectionHeader(
                'Resumen de la review',
                trailing: count == null
                    ? null
                    : Text(
                        '$count ${count == 1 ? 'run' : 'runs'}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: KodusColors.textDim,
                          fontFeatures: kTabularFigures,
                        ),
                      ),
              );
            },
          ),
          if (ref.title.isNotEmpty || (pr != null && pr.title.isNotEmpty))
            Text(
              (pr?.title ?? ref.title),
              style: theme.textTheme.titleSmall?.copyWith(
                color: KodusColors.text,
                fontWeight: FontWeight.w700,
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              _InfoCell(
                icon: Icons.folder_outlined,
                label: 'Repositorio',
                value: repo.isEmpty ? '—' : repo,
              ),
              _InfoCell(
                icon: Icons.tag,
                label: 'Número',
                value: (pr?.number ?? ref.number)?.toString() ?? '—',
              ),
              if (author != null && author.isNotEmpty)
                _InfoCell(
                  icon: Icons.person_outline,
                  label: 'Autor',
                  value: author,
                ),
              if (pr?.provider != null && pr!.provider!.isNotEmpty)
                _InfoCell(
                  icon: Icons.hub_outlined,
                  label: 'Proveedor',
                  value: pr.provider!,
                ),
              if (pr?.reviewMode != null && pr!.reviewMode!.isNotEmpty)
                _InfoCell(
                  icon: Icons.tune,
                  label: 'Modo',
                  value: reviewModeLabel(pr.reviewMode),
                ),
              if (branches.isNotEmpty)
                _InfoCell(
                  icon: Icons.call_split,
                  label: 'Ramas',
                  value: branches,
                ),
              if ((pr?.openedAt ?? pr?.createdAt) != null)
                _InfoCell(
                  icon: Icons.calendar_today_outlined,
                  label: 'Abierto',
                  value: relativeTime(pr?.openedAt ?? pr?.createdAt),
                ),
              if (pr?.activityAt != null)
                _InfoCell(
                  icon: Icons.update,
                  label: 'Última actividad',
                  value: formatDateTime(pr?.activityAt),
                ),
              if (pr?.isDraft == true)
                const _InfoCell(
                  icon: Icons.edit_note,
                  label: 'Estado',
                  value: 'Borrador (draft)',
                ),
            ],
          ),
          if (pr != null &&
              (pr.headBranchRef != null || pr.baseBranchRef != null)) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: KodusColors.bg,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: KodusColors.border),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.call_split,
                    size: 13,
                    color: KodusColors.textDim,
                  ),
                  const SizedBox(width: 6),
                  if (pr.baseBranchRef != null)
                    Flexible(
                      child: Text(
                        pr.baseBranchRef!,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: KodusColors.textSecondary,
                        ),
                      ),
                    ),
                  if (pr.baseBranchRef != null &&
                      pr.headBranchRef != null) ...[
                    const SizedBox(width: 5),
                    const Icon(
                      Icons.arrow_back,
                      size: 12,
                      color: KodusColors.textDim,
                    ),
                    const SizedBox(width: 5),
                  ],
                  if (pr.headBranchRef != null)
                    Flexible(
                      child: Text(
                        pr.headBranchRef!,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: KodusColors.accent,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoCell extends StatelessWidget {
  const _InfoCell({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 13, color: KodusColors.textDim),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 9,
                  color: KodusColors.textDim,
                  letterSpacing: 0.7,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: KodusColors.text,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ApprovalPanel extends StatelessWidget {
  const _ApprovalPanel({required this.pr});

  final PullRequest pr;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kind = (pr.approvalDecisionKind ?? '').toLowerCase();
    if (kind.isEmpty) return const SizedBox.shrink();
    final (label, detail, color, icon) = switch (kind) {
      'approve' => (
        'Aprobado por Kody',
        'La revisión cumple los criterios y se aprueba.',
        KodusColors.green,
        Icons.verified_outlined,
      ),
      'hold' => (
        'En espera (hold)',
        'Hay hallazgos que impiden aprobar automáticamente.',
        KodusColors.orange,
        Icons.pause_circle_outline,
      ),
      'out-of-scope' => (
        'Fuera de alcance',
        'El cambio queda fuera del alcance de revisión configurado.',
        KodusColors.secondary,
        Icons.remove_circle_outline,
      ),
      'disabled' => (
        'Aprobación desactivada',
        'La aprobación automática está desactivada en esta instancia.',
        KodusColors.textDim,
        Icons.block,
      ),
      _ => (
        pr.approvalDecisionKind ?? '—',
        'Decisión de aprobación registrada por Kody.',
        KodusColors.textSecondary,
        Icons.gavel_outlined,
      ),
    };
    return KPanel(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: color.withValues(alpha: 0.28)),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'DECISIÓN DE APROBACIÓN',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: KodusColors.textDim,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const Spacer(),
                    StatusBadge(label: label, color: color, dense: true),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  pr.approvalReason != null && pr.approvalReason!.isNotEmpty
                      ? pr.approvalReason!
                      : detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: KodusColors.textSecondary,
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

class _RunTimelinePanel extends StatelessWidget {
  const _RunTimelinePanel({required this.pr, required this.onOpenRuns});

  final PullRequest pr;
  final VoidCallback onOpenRuns;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _runColor(pr.runStatus);
    return KPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            'Último run',
            trailing: TextButton(
              onPressed: onOpenRuns,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Ver todos'),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusBadge(
                label: runStatusLabel(pr.runStatus),
                color: color,
              ),
              if (pr.reviewMode != null && pr.reviewMode!.isNotEmpty)
                MetaChip(
                  icon: Icons.tune,
                  label: reviewModeLabel(pr.reviewMode),
                ),
              if (pr.runCreatedAt != null)
                MetaChip(
                  icon: Icons.play_arrow_outlined,
                  label: formatDateTime(pr.runCreatedAt),
                ),
              if (pr.runCreatedAt != null && pr.runUpdatedAt != null)
                MetaChip(
                  icon: Icons.timer_outlined,
                  label: _duration(pr.runCreatedAt, pr.runUpdatedAt),
                ),
            ],
          ),
          if (pr.runError != null && pr.runError!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: KodusColors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: KodusColors.red.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 14,
                    color: KodusColors.red,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: SelectableText(
                      pr.runError!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: KodusColors.red,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (pr.timeline.isNotEmpty) ...[
            const SizedBox(height: 12),
            _TimelineList(stages: pr.timeline),
          ],
        ],
      ),
    );
  }
}

class _TimelineList extends StatelessWidget {
  const _TimelineList({required this.stages});

  final List<ReviewTimelineStage> stages;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < stages.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == stages.length - 1 ? 0 : 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        color: _runColor(stages[i].status),
                        shape: BoxShape.circle,
                      ),
                    ),
                    if (i < stages.length - 1)
                      Container(
                        width: 1,
                        height: 24,
                        margin: const EdgeInsets.only(top: 3),
                        color: KodusColors.border,
                      ),
                  ],
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              stages[i].label,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: KodusColors.text,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (stages[i].finishedAt != null &&
                              stages[i].createdAt != null)
                            Text(
                              _duration(
                                stages[i].createdAt,
                                stages[i].finishedAt,
                              ),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: KodusColors.textDim,
                                fontFeatures: kTabularFigures,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 1),
                      Text(
                        [
                          runStatusLabel(stages[i].status),
                          if (stages[i].finishedAt != null)
                            formatDateTime(stages[i].finishedAt),
                        ].join(' · '),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: KodusColors.textDim,
                        ),
                      ),
                      if (stages[i].message != null &&
                          stages[i].message!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          stages[i].message!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: KodusColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _RunsTab extends StatelessWidget {
  const _RunsTab({required this.runs, required this.ref, required this.onRetry});

  final Future<List<PullRequest>>? runs;
  final PullRequestRef ref;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final future = runs;
    if (future == null) {
      return const EmptyState(
        icon: Icons.history_toggle_off,
        title: 'Historial de runs no disponible',
        detail:
            'El enlace no incluye repositoryId y número de review, así que no se puede consultar el historial de ejecuciones.',
      );
    }
    return FutureBuilder<List<PullRequest>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingPanel(rows: 4);
        }
        if (snapshot.hasError) {
          return ErrorPanel(
            message: 'No se pudo cargar el historial de runs',
            detail: snapshot.error.toString(),
            onRetry: onRetry,
          );
        }
        final list = [...?snapshot.data];
        if (list.isEmpty) {
          return const EmptyState(
            icon: Icons.history,
            title: 'Sin ejecuciones registradas',
            detail:
                'Cuando Kody vuelva a revisar esta review, las ejecuciones aparecerán aquí.',
          );
        }
        list.sort(
          (a, b) => (b.activityAt ?? DateTime(1970)).compareTo(
            a.activityAt ?? DateTime(1970),
          ),
        );
        final theme = Theme.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < list.length; i++) ...[
              ExpandablePanel(
                initiallyExpanded: i == 0,
                leading: _RunIcon(status: list[i].runStatus),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Run ${list.length - i}'
                        '${list[i].reviewMode != null ? ' · ${reviewModeLabel(list[i].reviewMode)}' : ''}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    StatusBadge(
                      label: runStatusLabel(list[i].runStatus),
                      color: _runColor(list[i].runStatus),
                      dense: true,
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (list[i].activityAt != null)
                        MetaChip(
                          icon: Icons.schedule_outlined,
                          label: formatDateTime(list[i].activityAt),
                        ),
                      if (list[i].runCreatedAt != null &&
                          list[i].runUpdatedAt != null)
                        MetaChip(
                          icon: Icons.timer_outlined,
                          label: _duration(
                            list[i].runCreatedAt,
                            list[i].runUpdatedAt,
                          ),
                        ),
                      if (list[i].suggestionsSent != null)
                        CountBadge(
                          icon: Icons.mark_chat_read_outlined,
                          count: list[i].suggestionsSent!,
                          color: KodusColors.green,
                          tooltip: 'Sugerencias enviadas',
                        ),
                      if ((list[i].suggestionsUnresolved ?? 0) > 0)
                        CountBadge(
                          icon: Icons.report_problem_outlined,
                          count: list[i].suggestionsUnresolved!,
                          color: KodusColors.red,
                          tooltip: 'Sugerencias sin resolver',
                        ),
                    ],
                  ),
                ),
                children: [
                  KeyValueRow(
                    label: 'Ejecución',
                    value: list[i].id,
                    monospace: true,
                  ),
                  if (list[i].prId != null)
                    KeyValueRow(
                      label: 'PR id',
                      value: list[i].prId!,
                      monospace: true,
                    ),
                  if (list[i].approvalDecisionKind != null)
                    KeyValueRow(
                      label: 'Decisión',
                      value: list[i].approvalDecisionKind!,
                    ),
                  if (list[i].approvalReason != null)
                    KeyValueRow(
                      label: 'Motivo',
                      value: list[i].approvalReason!,
                    ),
                  if (list[i].runError != null &&
                      list[i].runError!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    CodeBlock(label: 'Error', code: list[i].runError!),
                  ],
                  if (list[i].timeline.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Timeline',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: KodusColors.textDim,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _TimelineList(stages: list[i].timeline),
                  ],
                ],
              ),
              if (i < list.length - 1) const SizedBox(height: 8),
            ],
          ],
        );
      },
    );
  }
}

class _RunIcon extends StatelessWidget {
  const _RunIcon({this.status});

  final String? status;

  @override
  Widget build(BuildContext context) {
    final color = _runColor(status);
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Icon(
        status == 'success' || status == 'completed'
            ? Icons.check_rounded
            : status == 'error' || status == 'failed'
            ? Icons.close_rounded
            : Icons.autorenew_rounded,
        size: 15,
        color: color,
      ),
    );
  }
}

class _SuggestionsSummaryPanel extends StatelessWidget {
  const _SuggestionsSummaryPanel({
    required this.suggestions,
    required this.onOpenSuggestions,
  });

  final Future<_LoadOutcome> suggestions;
  final VoidCallback onOpenSuggestions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<_LoadOutcome>(
      future: suggestions,
      builder: (context, snapshot) {
        final outcome = snapshot.data;
        final data = outcome?.suggestions;
        return KPanel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                'Sugerencias de Kody',
                trailing: TextButton(
                  onPressed: onOpenSuggestions,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Ver sugerencias'),
                ),
              ),
              if (snapshot.connectionState == ConnectionState.waiting)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: SkeletonBlock(width: 200, height: 12),
                )
              else if (snapshot.hasError || outcome?.error != null)
                Text(
                  'No se pudieron cargar las sugerencias.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: KodusColors.textSecondary,
                  ),
                )
              else if (outcome?.unidentifiable == true)
                Text(
                  'No se puede identificar esta review para cargar sus sugerencias.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: KodusColors.textSecondary,
                  ),
                )
              else if (outcome?.noSession == true)
                Text(
                  'Sin sesión configurada.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: KodusColors.textSecondary,
                  ),
                )
              else if (data == null || data.isEmpty)
                Row(
                  children: [
                    const Icon(
                      Icons.check_circle_outline,
                      size: 15,
                      color: KodusColors.green,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Kody no generó sugerencias para esta review.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: KodusColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: 18,
                  runSpacing: 8,
                  children: [
                    MiniMetric(label: 'Total', value: '${data.totalCount}'),
                    MiniMetric(
                      label: 'Archivo',
                      value: '${data.files.length}',
                      color: KodusColors.accent,
                    ),
                    MiniMetric(
                      label: 'Nivel PR',
                      value: '${data.prLevel.length}',
                      color: KodusColors.secondary,
                    ),
                    MiniMetric(
                      label: 'Critical',
                      value: '${data.severityCounts['critical'] ?? 0}',
                      color: KodusColors.severity('critical'),
                    ),
                    MiniMetric(
                      label: 'High',
                      value: '${data.severityCounts['high'] ?? 0}',
                      color: KodusColors.severity('high'),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

class _SuggestionsTab extends StatelessWidget {
  const _SuggestionsTab({
    required this.suggestions,
    required this.severityFilter,
    required this.onSeverityChanged,
    required this.onRetry,
  });

  final Future<_LoadOutcome> suggestions;
  final String? severityFilter;
  final ValueChanged<String?> onSeverityChanged;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_LoadOutcome>(
      future: suggestions,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingPanel(rows: 5);
        }
        final outcome = snapshot.data;
        if (snapshot.hasError || outcome?.error != null) {
          return ErrorPanel(
            message: 'No se pudieron cargar las sugerencias',
            detail: snapshot.error?.toString() ?? outcome?.error.toString(),
            onRetry: onRetry,
          );
        }
        if (outcome == null || outcome.unidentifiable) {
          return const EmptyState(
            icon: Icons.link_off,
            title: 'No se puede identificar esta review',
            detail:
                'El enlace no incluye URL ni repositorio y número, así que no se pueden cargar sus sugerencias.',
          );
        }
        if (outcome.noSession) {
          return const EmptyState(
            icon: Icons.lock_outline,
            title: 'Sin sesión configurada',
          );
        }
        final data = outcome.suggestions;
        if (data == null || data.isEmpty) {
          return const EmptyState(
            icon: Icons.check_circle_outline,
            title: 'Sin sugerencias para esta review',
            detail:
                'Kody no generó sugerencias (o aún no ha revisado esta review).',
          );
        }
        final files = severityFilter == null
            ? data.files
            : data.files
                  .where((s) => s.normalizedSeverity == severityFilter)
                  .toList();
        final prLevel = severityFilter == null
            ? data.prLevel
            : data.prLevel
                  .where((s) => s.normalizedSeverity == severityFilter)
                  .toList();
        final grouped = <String, List<Suggestion>>{};
        for (final s in files) {
          final path = (s.filePath == null || s.filePath!.isEmpty)
              ? 'Sin archivo'
              : s.filePath!;
          grouped.putIfAbsent(path, () => []).add(s);
        }
        final sortedPaths = grouped.keys.toList()..sort();
        final severityCounts = data.severityCounts;
        final theme = Theme.of(context);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KPanel(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 18,
                    runSpacing: 8,
                    children: [
                      MiniMetric(label: 'Total', value: '${data.totalCount}'),
                      MiniMetric(
                        label: 'Ficheros',
                        value: '${data.files.length}',
                        color: KodusColors.accent,
                      ),
                      MiniMetric(
                        label: 'Nivel PR',
                        value: '${data.prLevel.length}',
                        color: KodusColors.secondary,
                      ),
                      for (final entry in severityCounts.entries)
                        MiniMetric(
                          label: severityLabel(entry.key),
                          value: '${entry.value}',
                          color: KodusColors.severity(entry.key),
                        ),
                    ],
                  ),
                  if (data.categoryCounts.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final entry in data.categoryCounts.entries)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: KodusColors.cardLv2,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: KodusColors.border),
                            ),
                            child: Text(
                              '${entry.key} · ${entry.value}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: KodusColors.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      PulseChip(
                        label: 'All',
                        value: data.files.length + data.prLevel.length,
                        active: severityFilter == null,
                        onTap: () => onSeverityChanged(null),
                      ),
                      for (final severity in const [
                        'critical',
                        'high',
                        'medium',
                        'low',
                      ])
                        PulseChip(
                          label: severityLabel(severity),
                          value:
                              (severityCounts[severity] ?? 0) +
                              data.prLevel
                                  .where(
                                    (s) => s.normalizedSeverity == severity,
                                  )
                                  .length,
                          color: KodusColors.severity(severity),
                          active: severityFilter == severity,
                          onTap: () => onSeverityChanged(
                            severityFilter == severity ? null : severity,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (prLevel.isNotEmpty) ...[
              const SectionHeader('A nivel de PR'),
              for (final s in prLevel) ...[
                _SuggestionCard(s: s),
                const SizedBox(height: 6),
              ],
            ],
            if (sortedPaths.isNotEmpty) ...[
              const SectionHeader('Por archivo'),
              for (final path in sortedPaths) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 6, top: 2),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.description_outlined,
                        size: 14,
                        color: KodusColors.accent,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          path,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: KodusColors.text,
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                      CountBadge(
                        icon: Icons.mark_chat_read_outlined,
                        count: grouped[path]!.length,
                        color: KodusColors.textSecondary,
                      ),
                    ],
                  ),
                ),
                for (final s in grouped[path]!) ...[
                  _SuggestionCard(s: s),
                  const SizedBox(height: 6),
                ],
              ],
            ],
            if (prLevel.isEmpty && sortedPaths.isEmpty)
              const EmptyState(
                icon: Icons.filter_alt_off_outlined,
                title: 'Sin sugerencias con esta severidad',
                compact: true,
              ),
          ],
        );
      },
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({required this.s});

  final Suggestion s;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = KodusColors.severity(s.normalizedSeverity);
    final delivery = (s.deliveryStatus ?? '').toLowerCase();
    final deliveryLabel = switch (delivery) {
      'sent' => 'Enviada',
      'failed' || 'failed_lines_mismatch' => 'Fallida',
      'not_sent' || '' => 'No enviada',
      _ => delivery,
    };
    final deliveryColor = switch (delivery) {
      'sent' => KodusColors.green,
      'failed' || 'failed_lines_mismatch' => KodusColors.red,
      _ => KodusColors.textDim,
    };

    return ExpandablePanel(
      leading: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Icon(Icons.lightbulb_outline, size: 15, color: color),
      ),
      title: Text(
        s.summary ?? 'Sugerencia',
        style: theme.textTheme.bodySmall?.copyWith(
          color: KodusColors.text,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SeverityBadge(severity: s.normalizedSeverity, dense: true),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: KodusColors.cardLv2,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: KodusColors.border),
              ),
              child: Text(
                s.categoryLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: KodusColors.textSecondary,
                ),
              ),
            ),
            MetaChip(icon: Icons.place_outlined, label: s.locationLabel),
            if (s.deliveryStatus != null &&
                s.deliveryStatus!.isNotEmpty)
              StatusBadge(
                label: deliveryLabel,
                color: deliveryColor,
                dense: true,
              ),
            if (s.createdAt != null)
              MetaChip(
                icon: Icons.schedule_outlined,
                label: relativeTime(s.createdAt),
              ),
          ],
        ),
      ),
      children: [
        if (s.content != null && s.content!.isNotEmpty) ...[
          Text(
            s.content!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: KodusColors.textSecondary,
              height: 1.45,
            ),
          ),
          if (s.existingCode != null || s.improvedCode != null)
            const SizedBox(height: 10),
        ],
        if (s.existingCode != null && s.existingCode!.isNotEmpty) ...[
          CodeBlock(
            label: 'Código actual${s.language != null && s.language!.isNotEmpty ? ' · ${s.language}' : ''}',
            code: s.existingCode!,
            color: KodusColors.red,
          ),
          const SizedBox(height: 8),
        ],
        if (s.improvedCode != null && s.improvedCode!.isNotEmpty)
          CodeBlock(
            label: 'Código propuesto',
            code: s.improvedCode!,
            color: KodusColors.green,
          ),
        if (s.filePath != null && s.filePath!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.description_outlined,
                size: 12,
                color: KodusColors.textDim,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: SelectableText(
                  s.locationLabel,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: KodusColors.textDim,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

Color _runColor(String? status) {
  final s = (status ?? '').toLowerCase();
  return switch (s) {
    'success' || 'completed' => KodusColors.green,
    'error' || 'failed' => KodusColors.red,
    'partial_error' => KodusColors.orange,
    'in_progress' || 'running' || 'executing' => KodusColors.info,
    'pending' || 'queued' => KodusColors.yellow,
    'stopped_by_budget' || 'cancelled' || 'skipped' => KodusColors.yellow,
    _ => KodusColors.textDim,
  };
}

String _duration(DateTime? start, DateTime? end) {
  if (start == null || end == null) return '—';
  final d = end.difference(start);
  if (d.isNegative) return '—';
  if (d.inSeconds < 60) return '${d.inSeconds}s';
  if (d.inMinutes < 60) {
    final seconds = d.inSeconds % 60;
    return seconds == 0 ? '${d.inMinutes}m' : '${d.inMinutes}m ${seconds}s';
  }
  final hours = d.inHours;
  final minutes = d.inMinutes % 60;
  return minutes == 0 ? '${hours}h' : '${hours}h ${minutes}m';
}
