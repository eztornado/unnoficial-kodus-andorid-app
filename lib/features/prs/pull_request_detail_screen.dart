import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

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

  @override
  void initState() {
    super.initState();
    _suggestions = _loadSuggestions();
  }

  /// Abre el PR en el proveedor (GitHub/GitLab…) en el navegador.
  Future<void> _openInProvider() async {
    final url = widget.ref.url;
    if (url == null || url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (!PullRequestRef.isSafeExternalUrl(url) || uri == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('URL del PR no disponible')),
        );
      }
      return;
    }
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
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
    setState(() => _suggestions = _loadSuggestions());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = widget.ref;

    return Scaffold(
      appBar: AppBar(
        title: Text('PR #${r.number ?? r.id}'),
        actions: [
          // Abrir el PR directamente en el proveedor (GitHub/GitLab…)
          // cuando la instancia informo su URL.
          if (r.hasExternalUrl)
            IconButton(
              tooltip: 'Abrir en el proveedor',
              icon: const Icon(Icons.open_in_new),
              onPressed: _openInProvider,
            ),
        ],
      ),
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
                ],
              ),
            ),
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
