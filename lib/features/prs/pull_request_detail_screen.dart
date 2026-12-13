import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/pull_request.dart';
import '../../core/models/suggestion.dart';
import '../../core/storage/session_controller.dart';
import 'state_chip.dart';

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

  /// ¿Hay suficiente información para pedir sugerencias?
  bool get identifiable =>
      (url != null && url!.isNotEmpty) ||
      (repositoryId != null && repositoryId!.isNotEmpty && number != null);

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

/// Detalle de un Pull Request: cabecera y sugerencias de review de Kody
/// (`GET /pull-requests/suggestions`).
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
  late Future<PullRequest?> _review;
  @override
  void initState() {
    super.initState();
    _suggestions = _loadSuggestions();
    _review = _loadReviewData();
  }

  /// Carga los executions de la instancia y localiza este PR (por id, url
  /// o repo+número) para mostrar el timeline de revisión de Kody.
  Future<PullRequest?> _loadReviewData() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return null;
    final r = widget.ref;
    try {
      final prs = await api.fetchPullRequests();
      for (final pr in prs) {
        if (pr.id == r.id ||
            (r.url != null && r.url!.isNotEmpty && pr.url == r.url) ||
            (pr.repository == r.repository && pr.number == r.number)) {
          return pr;
        }
      }
    } catch (_) {
      // Sin datos de revisión: la sección mostrará su estado vacío.
    }
    return null;
  }

  Future<_LoadOutcome> _loadSuggestions() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return const _LoadOutcome.noSession();
    if (!widget.ref.identifiable) {
      // El deep-link llegó sin url ni repositoryId+number: no se puede
      // identificar el PR. Estado diferenciado SIN reintento, porque
      // reintentar no cambiaría el resultado (review Kody, PR #5).
      return const _LoadOutcome.unidentifiable();
    }
    try {
      final suggestions = await api.fetchSuggestions(
        prUrl: widget.ref.url,
        repositoryId: widget.ref.repositoryId,
        prNumber: widget.ref.number,
      );
      return _LoadOutcome.data(suggestions);
    } catch (e) {
      return _LoadOutcome.failure(e);
    }
  }

  void _reload() {
    setState(() {
      _suggestions = _loadSuggestions();
      _review = _loadReviewData();
    });
  }

  /// Abre el PR en GitHub (decisiones manuales: merge, comentarios…).
  Future<void> _openInGitHub() async {
    final url = widget.ref.url;
    if (url == null || url.isEmpty) return;
    try {
      await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el enlace')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = widget.ref;

    return Scaffold(
      appBar: AppBar(title: Text('PR #${r.number ?? r.id}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      StateChip(state: r.state),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          r.repository,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    r.title.isEmpty ? 'Sin título' : r.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (r.url != null && r.url!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _openInGitHub,
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: const Text('Ver en GitHub'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Revisión de Kody',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          FutureBuilder<PullRequest?>(
            future: _review,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              final pr = snapshot.data;
              if (pr == null) {
                return const _SuggestionMessageCard(
                  icon: Icons.search_off,
                  message: 'Sin información de revisión',
                  detail: 'No se encontró este PR en las ejecuciones de '
                      'revisión de la instancia.',
                );
              }
              return _ReviewTimelineCard(pr: pr);
            },
          ),
          const SizedBox(height: 16),
          Text(
            'Sugerencias de Kody',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          FutureBuilder<_LoadOutcome>(
            future: _suggestions,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              final outcome =
                  snapshot.data ?? const _LoadOutcome.unidentifiable();
              if (outcome.unidentifiable) {
                return const _SuggestionMessageCard(
                  icon: Icons.link_off,
                  message: 'No se puede identificar este PR',
                  detail: 'El enlace no incluye URL ni repositorio y número, '
                      'así que no se pueden cargar sus sugerencias.',
                );
              }
              if (outcome.error != null) {
                return _SuggestionMessageCard(
                  icon: Icons.cloud_off_outlined,
                  message: 'No se pudieron cargar las sugerencias',
                  detail: outcome.error.toString(),
                  onRetry: _reload,
                );
              }
              if (outcome.noSession) {
                return const _SuggestionMessageCard(
                  icon: Icons.lock_outline,
                  message: 'Sin sesión configurada',
                );
              }
              final suggestions = outcome.suggestions;
              if (suggestions == null || suggestions.isEmpty) {
                return _SuggestionMessageCard(
                  icon: Icons.check_circle_outline,
                  message: 'Sin sugerencias para este PR',
                  detail: 'Kody no generó sugerencias (o aún no las ha '
                      'revisado).',
                );
              }
              return _SuggestionsLists(suggestions: suggestions);
            },
          ),
        ],
      ),
    );
  }
}

class _SuggestionsLists extends StatelessWidget {
  const _SuggestionsLists({required this.suggestions});

  final PRSuggestions suggestions;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (suggestions.prLevel.isNotEmpty) ...[
          _SectionHeader('A nivel de PR (${suggestions.prLevel.length})'),
          ...suggestions.prLevel.map((s) => _SuggestionTile(s: s)),
        ],
        if (suggestions.files.isNotEmpty) ...[
          _SectionHeader('Por archivo (${suggestions.files.length})'),
          ...suggestions.files.map((s) => _SuggestionTile(s: s)),
        ],
      ],
    );
  }
}

/// Tarjeta "Revisión de Kody": estado del run + timeline de etapas
/// (las de visibility 'primary', como la columna de la web).
class _ReviewTimelineCard extends StatelessWidget {
  const _ReviewTimelineCard({required this.pr});

  final PullRequest pr;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stages = pr.reviewTimeline
        .where((s) => s.visibility != 'secondary')
        .toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_awesome,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  'Estado: ${pr.runStatus ?? '—'}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Icon(Icons.check, size: 16, color: Colors.green.shade700),
                const SizedBox(width: 4),
                Text(
                  '${pr.suggestionsSent ?? 0}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: Colors.green.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: Colors.red.shade700,
                ),
                const SizedBox(width: 4),
                Text(
                  '${pr.suggestionsUnresolved ?? 0}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: Colors.red.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (stages.isEmpty)
              Text(
                'Sin timeline de revisión para este PR.',
                style: theme.textTheme.bodySmall,
              )
            else
              for (var i = 0; i < stages.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _StageIcon(status: stages[i].status),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              stages[i].stageLabel,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            if (stages[i].message != null &&
                                stages[i].message!.isNotEmpty &&
                                stages[i].message != stages[i].stageLabel)
                              Text(
                                stages[i].message!,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _hhmm(stages[i].createdAt),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }

  String _hhmm(DateTime? d) {
    if (d == null) return '';
    return '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }
}

/// Icono de estado de una etapa del timeline.
class _StageIcon extends StatelessWidget {
  const _StageIcon({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final lower = status.toLowerCase();
    final (icon, color) = switch (lower) {
      _ when lower.contains('success') => (
        Icons.check_circle,
        Colors.green.shade700,
      ),
      _ when lower.contains('running') ||
            lower.contains('progress') ||
            lower.contains('started') => (
        Icons.schedule,
        Colors.blue.shade700,
      ),
      _ when lower.contains('skipped') => (
        Icons.remove_circle_outline,
        Colors.grey,
      ),
      _ when lower.contains('error') || lower.contains('fail') => (
        Icons.error_outline,
        Colors.red.shade700,
      ),
      _ => (Icons.radio_button_unchecked, Colors.grey),
    };
    return Icon(icon, size: 18, color: color);
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({required this.s});

  final Suggestion s;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (s.normalizedSeverity) {
      'critical' => Colors.red,
      'high' => Colors.orange,
      'low' => Colors.blueGrey,
      _ => Colors.amber.shade700,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        shape: const Border(),
        leading: Icon(
          Icons.feedback_outlined,
          color: color,
        ),
        title: Text(
          s.summary ?? 'Sugerencia',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium,
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              Text(
                s.normalizedSeverity.toUpperCase(),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  s.locationLabel,
                  style: theme.textTheme.labelSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        children: [
          if (s.content != null && s.content!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(s.content!, style: theme.textTheme.bodySmall),
              ),
            ),
        ],
      ),
    );
  }
}

class _SuggestionMessageCard extends StatelessWidget {
  const _SuggestionMessageCard({
    required this.icon,
    required this.message,
    this.detail,
    this.onRetry,
  });

  final IconData icon;
  final String message;
  final String? detail;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(message, style: theme.textTheme.titleMedium),
            if (detail != null && detail!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                detail!,
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
