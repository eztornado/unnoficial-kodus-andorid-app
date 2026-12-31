import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/jwt.dart';
import '../../core/models/pull_request.dart';
import '../../core/providers/kodus_providers.dart';
import '../../core/storage/session_controller.dart';
import '../../ui/format.dart';
import '../../ui/theme.dart';
import '../../ui/kodus_colors.dart';
import '../../ui/widgets/common.dart';
import '../../ui/widgets/filter_sheet.dart';
import 'pull_request_detail_screen.dart';

/// Sección **Reviews** (antes PRs): ejecuciones de review de Kody agrupadas
/// por pull request, con el mismo lenguaje visual y filtros que el panel web.
class PullRequestsScreen extends ConsumerStatefulWidget {
  const PullRequestsScreen({super.key});

  @override
  ConsumerState<PullRequestsScreen> createState() => _PullRequestsScreenState();
}

class _PullRequestsScreenState extends ConsumerState<PullRequestsScreen> {
  static const _all = '__all__';

  late Future<List<PullRequest>> _future;
  final _searchController = TextEditingController();

  String _segment = 'all';
  String _searchField = 'title';
  String? _repository;
  String? _author;
  String? _runStatus;
  String? _prState;
  String? _suggestionFilter;
  String? _mode;
  String? _dateRange;
  List<PullRequest> _acumulado = const <PullRequest>[];
  int _pagina = 1;
  bool _hayMas = false;
  bool _cargandoMas = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<PullRequest>> _load() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return const [];
    final prs = await api.fetchPullRequests(limit: 100);
    _pagina = 1;
    _acumulado = prs;
    _hayMas = prs.length >= 100;
    return _acumulado;
  }

  /// Trae la página siguiente y la añade al listado acumulado.
  Future<void> _cargarMas() async {
    if (_cargandoMas || !_hayMas) return;
    final paginaSolicitada = _pagina + 1;
    final acumuladoAntes = _acumulado;
    final futureAntes = _future;
    var aplicado = false;
    setState(() => _cargandoMas = true);
    try {
      final api = ref.read(apiClientProvider);
      if (api != null) {
        final mas = await api.fetchPullRequests(
          limit: 100,
          page: paginaSolicitada,
        );
        // Si un _load/_refresh voló la lista mientras esta carga volaba,
        // el resultado ya no encaja con el estado: se descarta.
        final vigente = identical(_future, futureAntes) &&
            _pagina == paginaSolicitada - 1 &&
            identical(_acumulado, acumuladoAntes);
        if (vigente) {
          _pagina = paginaSolicitada;
          final idsExistentes = _acumulado.map((pr) => pr.id).toSet();
          _acumulado = [
            ..._acumulado,
            ...mas.where((pr) => !idsExistentes.contains(pr.id)),
          ];
          _hayMas = mas.length >= 100;
          aplicado = true;
        }
      }
    } catch (e, st) {
      debugPrint('Error al cargar más pull requests: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('No se pudieron cargar más reviews'),
            action: SnackBarAction(
              label: 'Reintentar',
              onPressed: _cargarMas,
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _cargandoMas = false;
          // Solo repinta con el acumulado si el resultado era vigente;
          // si una carga de página 1 voló mientras esta cargaba, su
          // propio _future manda y aquí no se pisa.
          if (aplicado) {
            _future = Future.value(_acumulado);
          }
        });
      }
    }
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() => _future = future);
    ref.invalidate(reviewStatsProvider);
    await future.catchError((_) => const <PullRequest>[]);
  }

  void _reload() {
    setState(() => _future = _load());
    ref.invalidate(reviewStatsProvider);
  }

  void _clearFilters() {
    setState(() {
      _searchController.clear();
      _segment = 'all';
      _searchField = 'title';
      _repository = null;
      _author = null;
      _runStatus = null;
      _prState = null;
      _suggestionFilter = null;
      _mode = null;
      _dateRange = null;
    });
  }

  String _runBucket(String? status) {
    final s = (status ?? '').toLowerCase();
    if (s == 'success' || s == 'completed') return 'success';
    if (s == 'error' ||
        s == 'failed' ||
        s == 'partial_error' ||
        s == 'stopped_by_budget' ||
        s == 'cancelled') {
      return 'error';
    }
    if (s == 'in_progress' ||
        s == 'running' ||
        s == 'executing' ||
        s == 'pending' ||
        s == 'queued') {
      return 'in_progress';
    }
    return 'other';
  }

  bool _needsAttention(PullRequest pr) {
    final kind = (pr.approvalDecisionKind ?? '').toLowerCase();
    return _runBucket(pr.runStatus) == 'error' ||
        kind == 'hold' ||
        kind == 'out-of-scope' ||
        (pr.suggestionsFailed ?? 0) > 0 ||
        (pr.suggestionsUnresolved ?? 0) > 0;
  }

  bool _isErrored(PullRequest pr) => _runBucket(pr.runStatus) == 'error';

  bool _isAwaiting(PullRequest pr) =>
      _runBucket(pr.runStatus) == 'in_progress';

  Set<String> _identities() {
    final token = ref.read(sessionProvider).token;
    if (token == null) return const {};
    final payload = decodeJwtPayload(token);
    if (payload == null) return const {};
    final out = <String>{};
    void add(Object? v) {
      if (v == null) return;
      final s = v.toString().trim().toLowerCase();
      if (s.isNotEmpty) {
        out.add(s);
        if (s.contains('@')) out.add(s.split('@').first);
      }
    }

    add(payload['email']);
    add(payload['username']);
    add(payload['name']);
    add(payload['preferred_username']);
    add(payload['sub']);
    final user = payload['user'];
    if (user is Map<String, dynamic>) {
      add(user['email']);
      add(user['username']);
      add(user['name']);
      add(user['sub']);
      add(user['id']);
    }
    return out;
  }

  bool _isMine(PullRequest pr, Set<String> identities) {
    final author = (pr.author ?? '').trim().toLowerCase();
    return author.isNotEmpty && identities.contains(author);
  }

  bool _matchesBase(
    PullRequest pr, {
    required Set<String> identities,
    required List<PullRequestGroup> allGroups,
  }) {
    if (_repository != null && pr.repository != _repository) return false;
    if (_author != null && (pr.author ?? '') != _author) return false;
    if (_runStatus != null && _runBucket(pr.runStatus) != _runStatus) {
      return false;
    }
    if (_prState != null) {
      final state = pr.state.toLowerCase();
      if (_prState == 'open' && !pr.isOpen) return false;
      if (_prState == 'merged' && state != 'merged') return false;
      if (_prState == 'closed' && state != 'closed') return false;
    }
    if (_suggestionFilter != null) {
      final sent = pr.suggestionsSent ?? 0;
      final failed = pr.suggestionsFailed ?? 0;
      if (_suggestionFilter == 'with' && sent == 0) return false;
      if (_suggestionFilter == 'without' && sent > 0) return false;
      if (_suggestionFilter == 'failed' && failed == 0) return false;
    }
    if (_mode != null &&
        (pr.reviewMode ?? '').toLowerCase() != _mode) {
      return false;
    }
    if (_dateRange != null) {
      final at = pr.activityAt;
      if (at == null) return false;
      final now = DateTime.now();
      final local = at.toLocal();
      if (_dateRange == 'today') {
        if (local.year != now.year ||
            local.month != now.month ||
            local.day != now.day) {
          return false;
        }
      } else if (_dateRange == '7d') {
        if (local.isBefore(now.subtract(const Duration(days: 7)))) {
          return false;
        }
      } else if (_dateRange == '30d') {
        if (local.isBefore(now.subtract(const Duration(days: 30)))) {
          return false;
        }
      }
    }
    final query = _searchController.text.trim().toLowerCase();
    if (query.isNotEmpty) {
      if (_searchField == 'number') {
        final number = pr.number?.toString() ?? '';
        if (!number.contains(query)) return false;
      } else {
        final haystack = '${pr.title} ${pr.repository}'.toLowerCase();
        if (!haystack.contains(query)) return false;
      }
    }
    return true;
  }

  bool _matchesSegment(
    PullRequestGroup group,
    String segment,
    Set<String> identities,
  ) {
    final pr = group.latest;
    return switch (segment) {
      'attention' => _needsAttention(pr),
      'errored' => _isErrored(pr),
      'awaiting' => _isAwaiting(pr),
      'mine' => _isMine(pr, identities),
      _ => true,
    };
  }

  Future<void> _openExternal(String? url) async {
    if (!PullRequestRef.isSafeExternalUrl(url)) return;
    try {
      final ok = await launchUrl(
        Uri.parse(url!),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) {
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

  Future<void> _pick({
    required String title,
    String? subtitle,
    required List<SheetOption<String>> options,
    required String selected,
    required ValueChanged<String?> onChanged,
  }) async {
    final result = await showOptionSheet<String>(
      context: context,
      title: title,
      subtitle: subtitle,
      options: options,
      selected: selected,
    );
    if (result == null || !mounted) return;
    onChanged(result == _all ? null : result);
  }

  Future<void> _pickRepository(List<String> repos) => _pick(
    title: 'Repositorio',
    subtitle: 'Filtra las reviews por repositorio',
    selected: _repository ?? _all,
    onChanged: (v) => setState(() => _repository = v),
    options: [
      const SheetOption(
        value: _all,
        label: 'Todos los repositorios',
        icon: Icons.folder_copy_outlined,
      ),
      for (final r in repos)
        SheetOption(
          value: r,
          label: shortRepo(r),
          subtitle: r,
          icon: Icons.folder_outlined,
        ),
    ],
  );

  Future<void> _pickAuthor(List<String> authors) => _pick(
    title: 'Autor',
    subtitle: 'Filtra por autor del pull request',
    selected: _author ?? _all,
    onChanged: (v) => setState(() => _author = v),
    options: [
      const SheetOption(
        value: _all,
        label: 'Cualquier autor',
        icon: Icons.people_outline,
      ),
      for (final a in authors)
        SheetOption(
          value: a,
          label: a,
          icon: Icons.person_outline,
        ),
    ],
  );

  Future<void> _pickRunStatus() => _pick(
    title: 'Estado del review',
    subtitle: 'Resultado de la última ejecución de Kody',
    selected: _runStatus ?? _all,
    onChanged: (v) => setState(() => _runStatus = v),
    options: const [
      SheetOption(value: _all, label: 'Cualquier estado', icon: Icons.all_inclusive),
      SheetOption(
        value: 'success',
        label: 'Success',
        icon: Icons.check_circle_outline,
        color: KodusColors.green,
      ),
      SheetOption(
        value: 'error',
        label: 'Error',
        icon: Icons.error_outline,
        color: KodusColors.red,
      ),
      SheetOption(
        value: 'in_progress',
        label: 'En progreso / pendiente',
        icon: Icons.autorenew,
        color: KodusColors.info,
      ),
      SheetOption(
        value: 'other',
        label: 'Otro',
        icon: Icons.more_horiz,
        color: KodusColors.textSecondary,
      ),
    ],
  );

  Future<void> _pickPrState() => _pick(
    title: 'Estado del PR',
    selected: _prState ?? _all,
    onChanged: (v) => setState(() => _prState = v),
    options: const [
      SheetOption(value: _all, label: 'Cualquier estado', icon: Icons.all_inclusive),
      SheetOption(
        value: 'open',
        label: 'Open',
        icon: Icons.call_merge,
        color: KodusColors.info,
      ),
      SheetOption(
        value: 'merged',
        label: 'Merged',
        icon: Icons.merge,
        color: KodusColors.green,
      ),
      SheetOption(
        value: 'closed',
        label: 'Closed',
        icon: Icons.cancel_outlined,
        color: KodusColors.red,
      ),
    ],
  );

  Future<void> _pickSuggestions() => _pick(
    title: 'Sugerencias',
    selected: _suggestionFilter ?? _all,
    onChanged: (v) => setState(() => _suggestionFilter = v),
    options: const [
      SheetOption(value: _all, label: 'Todas', icon: Icons.all_inclusive),
      SheetOption(
        value: 'with',
        label: 'Con sugerencias enviadas',
        icon: Icons.mark_chat_read_outlined,
        color: KodusColors.green,
      ),
      SheetOption(
        value: 'without',
        label: 'Sin sugerencias',
        icon: Icons.chat_bubble_outline,
        color: KodusColors.textSecondary,
      ),
      SheetOption(
        value: 'failed',
        label: 'Con sugerencias fallidas',
        icon: Icons.error_outline,
        color: KodusColors.red,
      ),
    ],
  );

  Future<void> _pickMode() => _pick(
    title: 'Modo de review',
    selected: _mode ?? _all,
    onChanged: (v) => setState(() => _mode = v),
    options: const [
      SheetOption(value: _all, label: 'Cualquier modo', icon: Icons.all_inclusive),
      SheetOption(value: 'balanced', label: 'Balanced', icon: Icons.balance),
      SheetOption(value: 'heavy', label: 'Heavy', icon: Icons.bolt),
      SheetOption(value: 'ultra', label: 'Ultra', icon: Icons.diamond_outlined),
    ],
  );

  Future<void> _pickDate() => _pick(
    title: 'Actividad',
    subtitle: 'Fecha de la última ejecución del review',
    selected: _dateRange ?? _all,
    onChanged: (v) => setState(() => _dateRange = v),
    options: const [
      SheetOption(value: _all, label: 'Cualquier fecha', icon: Icons.all_inclusive),
      SheetOption(value: 'today', label: 'Hoy', icon: Icons.today_outlined),
      SheetOption(
        value: '7d',
        label: 'Últimos 7 días',
        icon: Icons.date_range_outlined,
      ),
      SheetOption(
        value: '30d',
        label: 'Últimos 30 días',
        icon: Icons.calendar_month_outlined,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final statsAsync = ref.watch(reviewStatsProvider);
    final session = ref.watch(sessionProvider);
    final identities = _identities();
    final connected = session.baseUrl != null;

    return FutureBuilder<List<PullRequest>>(
      future: _future,
      builder: (context, snapshot) {
        final loading =
            snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData;
        final executions = snapshot.data ?? const <PullRequest>[];
        final groups = groupPullRequests(executions);

        final baseGroups = groups
            .where(
              (g) => _matchesBase(
                g.latest,
                identities: identities,
                allGroups: groups,
              ),
            )
            .toList();

        int segmentCount(String segment) =>
            baseGroups.where((g) => _matchesSegment(g, segment, identities)).length;

        final visibleGroups = _segment == 'all'
            ? baseGroups
            : baseGroups
                  .where((g) => _matchesSegment(g, _segment, identities))
                  .toList();

        final stats = statsAsync.valueOrNull;
        final reviewedToday =
            stats?.reviewedToday ?? _countToday(executions);
        final needsAttention =
            stats?.needsAttention ?? _countNeedsAttention(executions);
        final erroredToday =
            stats?.erroredToday ?? _countErroredToday(executions);
        final awaiting =
            stats?.awaitingReview ?? _countAwaiting(executions);

        final repos = groups
            .map((g) => g.latest.repository)
            .where((r) => r.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
        final authors = groups
            .map((g) => g.latest.author ?? '')
            .where((a) => a.isNotEmpty)
            .toSet()
            .toList()
          ..sort();

        final activeFilters = <Widget>[
          if (_searchController.text.trim().isNotEmpty)
            ActiveFilterChip(
              label:
                  '${_searchField == 'number' ? 'Número' : 'Título'}: ${_searchController.text.trim()}',
              onRemove: () {
                _searchController.clear();
                setState(() {});
              },
            ),
          if (_repository != null)
            ActiveFilterChip(
              label: 'Repo: ${shortRepo(_repository!)}',
              onRemove: () => setState(() => _repository = null),
            ),
          if (_author != null)
            ActiveFilterChip(
              label: 'Autor: $_author',
              onRemove: () => setState(() => _author = null),
            ),
          if (_runStatus != null)
            ActiveFilterChip(
              label:
                  'Review: ${switch (_runStatus) { 'success' => 'Success', 'error' => 'Error', 'in_progress' => 'En progreso', _ => 'Otro' }}',
              onRemove: () => setState(() => _runStatus = null),
            ),
          if (_prState != null)
            ActiveFilterChip(
              label: 'PR: ${prStateLabel(_prState)}',
              onRemove: () => setState(() => _prState = null),
            ),
          if (_suggestionFilter != null)
            ActiveFilterChip(
              label:
                  'Sugerencias: ${switch (_suggestionFilter) { 'with' => 'con enviadas', 'without' => 'sin enviadas', _ => 'con fallidas' }}',
              onRemove: () => setState(() => _suggestionFilter = null),
            ),
          if (_mode != null)
            ActiveFilterChip(
              label: 'Modo: ${reviewModeLabel(_mode)}',
              onRemove: () => setState(() => _mode = null),
            ),
          if (_dateRange != null)
            ActiveFilterChip(
              label:
                  'Fecha: ${switch (_dateRange) { 'today' => 'hoy', '7d' => '7 días', _ => '30 días' }}',
              onRemove: () => setState(() => _dateRange = null),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ScreenHeader(
                      eyebrow: 'Code review',
                      title: 'Reviews',
                      count: loading ? null : '${groups.length}',
                      subtitle:
                          'Ejecuciones de review de Kody agrupadas por pull request, con el detalle de sugerencias y runs.',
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
                          if (!connected)
                            const Padding(
                              padding: EdgeInsets.only(bottom: 10),
                              child: ErrorPanel(
                                message: 'Sin sesión configurada',
                                detail:
                                    'Conecta tu instancia de Kodus para cargar las reviews.',
                                compact: true,
                              ),
                            ),
                          _MetricsGrid(
                            reviewedToday: reviewedToday,
                            needsAttention: needsAttention,
                            erroredToday: erroredToday,
                            awaiting: awaiting,
                            totalExecutions: stats?.totalExecutions,
                            distinctPrs: stats?.distinctPrs,
                          ),
                          const SizedBox(height: 12),
                          _SegmentsRow(
                            counts: {
                              'all': segmentCount('all'),
                              'attention': segmentCount('attention'),
                              'errored': segmentCount('errored'),
                              'awaiting': segmentCount('awaiting'),
                              'mine': segmentCount('mine'),
                            },
                            selected: _segment,
                            onChanged: (value) =>
                                setState(() => _segment = value),
                          ),
                          const SizedBox(height: 10),
                          _SearchAndFilters(
                            controller: _searchController,
                            searchField: _searchField,
                            onSearchFieldChanged: (value) =>
                                setState(() => _searchField = value),
                            onSearchChanged: (_) => setState(() {}),
                            onClearSearch: () {
                              _searchController.clear();
                              setState(() {});
                            },
                            repositoryLabel: 'Repositorio',
                            onRepository: () => _pickRepository(repos),
                            authorLabel: 'Autor',
                            onAuthor: () => _pickAuthor(authors),
                            runStatusLabel: 'Estado del review',
                            onRunStatus: _pickRunStatus,
                            prStateLabel: 'Estado PR',
                            onPrState: _pickPrState,
                            suggestionsLabel: 'Sugerencias',
                            onSuggestions: _pickSuggestions,
                            modeLabel: 'Modo',
                            onMode: _pickMode,
                            dateLabel: 'Fecha',
                            onDate: _pickDate,
                            hasRepository: _repository != null,
                            hasAuthor: _author != null,
                            hasRunStatus: _runStatus != null,
                            hasPrState: _prState != null,
                            hasSuggestions: _suggestionFilter != null,
                            hasMode: _mode != null,
                            hasDate: _dateRange != null,
                          ),
                          if (activeFilters.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ...activeFilters,
                                TextButton(
                                  onPressed: _clearFilters,
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text('Limpiar filtros'),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          if (loading)
                            const LoadingPanel(rows: 6)
                          else if (snapshot.hasError)
                            ErrorPanel(
                              message: 'No se pudieron cargar las reviews',
                              detail: snapshot.error.toString(),
                              onRetry: _reload,
                            )
                          else if (groups.isEmpty)
                            EmptyState(
                              icon: Icons.rate_review_outlined,
                              title: 'Sin reviews todavía',
                              detail:
                                  'Cuando Kody revise pull requests en tus repositorios conectados, las ejecuciones aparecerán aquí.',
                              actionLabel: 'Actualizar',
                              onAction: _reload,
                            )
                          else if (visibleGroups.isEmpty)
                            EmptyState(
                              icon: Icons.filter_alt_off_outlined,
                              title: 'Sin reviews con estos filtros',
                              detail:
                                  'Prueba a ampliar el segmento o quitar algunos filtros.',
                              actionLabel: 'Limpiar filtros',
                              onAction: _clearFilters,
                            )
                          else ...[
                            _ListSummary(
                              shown: visibleGroups.length,
                              total: groups.length,
                              executions: executions.length,
                              loadingStats: statsAsync.isLoading,
                            ),
                            const SizedBox(height: 6),
                            for (final group in visibleGroups)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: _ReviewRowCard(
                                  group: group,
                                  onTap: () => context.push(
                                    PullRequestRef.fromPullRequest(
                                      group.latest,
                                    ).toUri().toString(),
                                  ),
                                  onOpenExternal: () =>
                                      _openExternal(group.latest.url),
                                ),
                              ),
                            if (_hayMas)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Center(
                                  child: _cargandoMas
                                      ? const SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.4,
                                          ),
                                        )
                                      : OutlinedButton.icon(
                                          onPressed: _cargarMas,
                                          icon: const Icon(
                                            Icons.unfold_more,
                                            size: 16,
                                          ),
                                          label: const Text('Cargar más'),
                                        ),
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
          ),
        );
      },
    );
  }

  int _countToday(List<PullRequest> executions) {
    final now = DateTime.now();
    return executions.where((pr) {
      final at = pr.activityAt?.toLocal();
      return at != null &&
          at.year == now.year &&
          at.month == now.month &&
          at.day == now.day;
    }).length;
  }

  int _countNeedsAttention(List<PullRequest> executions) {
    final groups = groupPullRequests(executions);
    return groups.where((g) => _needsAttention(g.latest)).length;
  }

  int _countErroredToday(List<PullRequest> executions) {
    final now = DateTime.now();
    return executions.where((pr) {
      final at = pr.activityAt?.toLocal();
      return _isErrored(pr) &&
          at != null &&
          at.year == now.year &&
          at.month == now.month &&
          at.day == now.day;
    }).length;
  }

  int _countAwaiting(List<PullRequest> executions) {
    final groups = groupPullRequests(executions);
    return groups.where((g) => _isAwaiting(g.latest)).length;
  }
}

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({
    required this.reviewedToday,
    required this.needsAttention,
    required this.erroredToday,
    required this.awaiting,
    this.totalExecutions,
    this.distinctPrs,
  });

  final int reviewedToday;
  final int needsAttention;
  final int erroredToday;
  final int awaiting;
  final int? totalExecutions;
  final int? distinctPrs;

  @override
  Widget build(BuildContext context) {
    final cards = [
      StatCard(
        icon: Icons.fact_check_outlined,
        label: 'Reviewed today',
        value: '$reviewedToday',
        accent: KodusColors.accent,
        detail: distinctPrs == null
            ? null
            : '$distinctPrs reviews · ${totalExecutions ?? 0} runs',
      ),
      StatCard(
        icon: Icons.warning_amber_rounded,
        label: 'Needs attention',
        value: '$needsAttention',
        accent: KodusColors.orange,
        detail: 'Revisión o decisión pendiente',
      ),
      StatCard(
        icon: Icons.error_outline,
        label: 'Errored today',
        value: '$erroredToday',
        accent: KodusColors.red,
        detail: 'Ejecuciones con error',
      ),
      StatCard(
        icon: Icons.hourglass_top_outlined,
        label: 'Awaiting review',
        value: '$awaiting',
        accent: KodusColors.info,
        detail: 'En cola o en progreso',
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 820 ? 4 : 2;
        final width =
            (constraints.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final card in cards)
              SizedBox(width: width, child: card),
          ],
        );
      },
    );
  }
}

class _SegmentsRow extends StatelessWidget {
  const _SegmentsRow({
    required this.counts,
    required this.selected,
    required this.onChanged,
  });

  final Map<String, int> counts;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    const segments = [
      ('all', 'All', 'Todas las reviews'),
      ('attention', 'Needs attention', 'Reviews que requieren atención'),
      ('errored', 'Errored', 'Reviews con error'),
      ('awaiting', 'Awaiting', 'Reviews en progreso o pendientes'),
      ('mine', 'Mine', 'Reviews de tus pull requests'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (value, label, tooltip) in segments)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: PulseChip(
                label: label,
                value: counts[value] ?? 0,
                active: selected == value,
                tooltip: tooltip,
                onTap: () => onChanged(value),
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchAndFilters extends StatelessWidget {
  const _SearchAndFilters({
    required this.controller,
    required this.searchField,
    required this.onSearchFieldChanged,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.repositoryLabel,
    required this.onRepository,
    required this.authorLabel,
    required this.onAuthor,
    required this.runStatusLabel,
    required this.onRunStatus,
    required this.prStateLabel,
    required this.onPrState,
    required this.suggestionsLabel,
    required this.onSuggestions,
    required this.modeLabel,
    required this.onMode,
    required this.dateLabel,
    required this.onDate,
    required this.hasRepository,
    required this.hasAuthor,
    required this.hasRunStatus,
    required this.hasPrState,
    required this.hasSuggestions,
    required this.hasMode,
    required this.hasDate,
  });

  final TextEditingController controller;
  final String searchField;
  final ValueChanged<String> onSearchFieldChanged;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final String repositoryLabel;
  final VoidCallback onRepository;
  final String authorLabel;
  final VoidCallback onAuthor;
  final String runStatusLabel;
  final VoidCallback onRunStatus;
  final String prStateLabel;
  final VoidCallback onPrState;
  final String suggestionsLabel;
  final VoidCallback onSuggestions;
  final String modeLabel;
  final VoidCallback onMode;
  final String dateLabel;
  final VoidCallback onDate;
  final bool hasRepository;
  final bool hasAuthor;
  final bool hasRunStatus;
  final bool hasPrState;
  final bool hasSuggestions;
  final bool hasMode;
  final bool hasDate;

  @override
  Widget build(BuildContext context) {
    final searchBox = TextField(
      controller: controller,
      onChanged: onSearchChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: searchField == 'number'
            ? 'Buscar por número (ej. 42)…'
            : 'Buscar por título o repositorio…',
        prefixIcon: const Icon(Icons.search, size: 17),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Limpiar búsqueda',
                onPressed: onClearSearch,
                icon: const Icon(Icons.close, size: 16),
              ),
      ),
    );

    final searchMode = SegmentedControl<String>(
      compact: true,
      selected: searchField,
      onChanged: onSearchFieldChanged,
      options: const [
        SegmentOption(value: 'title', label: 'Title', icon: Icons.title),
        SegmentOption(
          value: 'number',
          label: 'Number',
          icon: Icons.tag,
        ),
      ],
    );

    final filters = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        FilterButton(
          label: repositoryLabel,
          icon: Icons.folder_outlined,
          active: hasRepository,
          onTap: onRepository,
        ),
        FilterButton(
          label: authorLabel,
          icon: Icons.person_outline,
          active: hasAuthor,
          onTap: onAuthor,
        ),
        FilterButton(
          label: runStatusLabel,
          icon: Icons.fact_check_outlined,
          active: hasRunStatus,
          onTap: onRunStatus,
        ),
        FilterButton(
          label: prStateLabel,
          icon: Icons.call_merge,
          active: hasPrState,
          onTap: onPrState,
        ),
        FilterButton(
          label: suggestionsLabel,
          icon: Icons.mark_chat_read_outlined,
          active: hasSuggestions,
          onTap: onSuggestions,
        ),
        FilterButton(
          label: modeLabel,
          icon: Icons.tune,
          active: hasMode,
          onTap: onMode,
        ),
        FilterButton(
          label: dateLabel,
          icon: Icons.date_range_outlined,
          active: hasDate,
          onTap: onDate,
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: searchBox),
                  const SizedBox(width: 8),
                  searchMode,
                ],
              ),
              const SizedBox(height: 8),
              filters,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            searchBox,
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerLeft, child: searchMode),
            const SizedBox(height: 8),
            filters,
          ],
        );
      },
    );
  }
}

class _ListSummary extends StatelessWidget {
  const _ListSummary({
    required this.shown,
    required this.total,
    required this.executions,
    required this.loadingStats,
  });

  final int shown;
  final int total;
  final int executions;
  final bool loadingStats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          'Mostrando $shown de $total reviews · $executions ejecuciones',
          style: theme.textTheme.labelSmall?.copyWith(
            color: KodusColors.textDim,
            fontFeatures: kTabularFigures,
          ),
        ),
        const Spacer(),
        if (loadingStats)
          const SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 1.6),
          ),
      ],
    );
  }
}

class _ReviewRowCard extends StatelessWidget {
  const _ReviewRowCard({
    required this.group,
    required this.onTap,
    required this.onOpenExternal,
  });

  final PullRequestGroup group;
  final VoidCallback onTap;
  final VoidCallback onOpenExternal;

  @override
  Widget build(BuildContext context) {
    final pr = group.latest;
    final theme = Theme.of(context);
    final hasExternal = PullRequestRef.isSafeExternalUrl(pr.url);
    final repoLabel = shortRepo(pr.repository);

    final badges = Wrap(
      spacing: 5,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (pr.state != 'unknown')
          StatusBadge(
            label: prStateLabel(pr.state),
            color: KodusColors.status(pr.state),
            dense: true,
          ),
        if (pr.isDraft)
          const StatusBadge(
            label: 'Draft',
            color: KodusColors.yellow,
            dense: true,
          ),
        if (pr.runStatus != null && pr.runStatus!.isNotEmpty)
          StatusBadge(
            label: runStatusLabel(pr.runStatus),
            color: KodusColors.status(
              pr.runStatus == 'partial_error'
                  ? 'partial_error'
                  : pr.runStatus == 'success'
                  ? 'success'
                  : pr.runStatus == 'error' || pr.runStatus == 'failed'
                  ? 'error'
                  : pr.runStatus!,
            ),
            dense: true,
          ),
      ],
    );

    final meta = Wrap(
      spacing: 10,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (pr.author != null && pr.author!.isNotEmpty)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InitialsAvatar(name: pr.author!, size: 18),
              const SizedBox(width: 5),
              Text(
                pr.author!,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: KodusColors.textSecondary,
                ),
              ),
            ],
          ),
        if (pr.reviewMode != null && pr.reviewMode!.isNotEmpty)
          MetaChip(
            icon: Icons.tune,
            label: reviewModeLabel(pr.reviewMode),
          ),
        if (pr.suggestionsSent != null)
          CountBadge(
            icon: Icons.mark_chat_read_outlined,
            count: pr.suggestionsSent!,
            color: KodusColors.green,
            tooltip: 'Sugerencias enviadas',
          ),
        if ((pr.suggestionsUnresolved ?? 0) > 0)
          CountBadge(
            icon: Icons.report_problem_outlined,
            count: pr.suggestionsUnresolved!,
            color: KodusColors.red,
            tooltip: 'Sugerencias sin resolver',
          ),
        if ((pr.suggestionsFailed ?? 0) > 0)
          CountBadge(
            icon: Icons.error_outline,
            count: pr.suggestionsFailed!,
            color: KodusColors.red,
            tooltip: 'Sugerencias fallidas',
          ),
        if ((pr.suggestionsFiltered ?? 0) > 0)
          CountBadge(
            icon: Icons.filter_alt_outlined,
            count: pr.suggestionsFiltered!,
            color: KodusColors.textSecondary,
            tooltip: 'Sugerencias filtradas',
          ),
        if (group.hasMultipleRuns)
          CountBadge(
            icon: Icons.history,
            count: group.reviewCount,
            color: KodusColors.info,
            tooltip: 'Ejecuciones del review',
          ),
        if (pr.activityAt != null)
          MetaChip(
            icon: Icons.schedule_outlined,
            label: relativeTime(pr.activityAt),
          ),
      ],
    );

    final identity = Row(
      children: [
        Flexible(
          child: Text(
            repoLabel.isEmpty ? 'Repositorio' : repoLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: KodusColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (pr.number != null) ...[
          const SizedBox(width: 5),
          Text(
            '#${pr.number}',
            style: theme.textTheme.labelMedium?.copyWith(
              color: KodusColors.accent,
              fontFeatures: kTabularFigures,
            ),
          ),
        ],
      ],
    );

    final title = Text(
      pr.title.isEmpty ? 'Sin título' : pr.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: KodusColors.text,
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
    );

    return KPanel(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 760) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 150,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      identity,
                      const SizedBox(height: 4),
                      if (pr.updatedAt != null || pr.activityAt != null)
                        Text(
                          formatDateTime(pr.activityAt),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: KodusColors.textDim,
                            fontFeatures: kTabularFigures,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      title,
                      const SizedBox(height: 5),
                      meta,
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 145,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      badges,
                      if (pr.approvalDecisionKind != null) ...[
                        const SizedBox(height: 4),
                        _ApprovalBadge(
                          kind: pr.approvalDecisionKind,
                          reason: pr.approvalReason,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (hasExternal)
                  IconButton(
                    tooltip: 'Abrir en el proveedor',
                    onPressed: onOpenExternal,
                    icon: const Icon(Icons.open_in_new, size: 16),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 30,
                      height: 30,
                    ),
                  )
                else
                  const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: KodusColors.textDim,
                  ),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: identity),
                  ...badges.children,
                  const SizedBox(width: 4),
                  if (hasExternal)
                    InkWell(
                      onTap: onOpenExternal,
                      borderRadius: BorderRadius.circular(4),
                      child: const Padding(
                        padding: EdgeInsets.all(3),
                        child: Icon(
                          Icons.open_in_new,
                          size: 14,
                          color: KodusColors.textDim,
                        ),
                      ),
                    )
                  else
                    const Icon(
                      Icons.chevron_right,
                      size: 17,
                      color: KodusColors.textDim,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              title,
              const SizedBox(height: 8),
              meta,
            ],
          );
        },
      ),
    );
  }
}

class _ApprovalBadge extends StatelessWidget {
  const _ApprovalBadge({required this.kind, this.reason});

  final String? kind;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final k = (kind ?? '').toLowerCase();
    final (label, color) = switch (k) {
      'approve' => ('Approved', KodusColors.green),
      'hold' => ('On hold', KodusColors.orange),
      'out-of-scope' => ('Out of scope', KodusColors.secondary),
      'disabled' => ('Disabled', KodusColors.textDim),
      _ => (kind ?? '—', KodusColors.textDim),
    };
    return Tooltip(
      message: reason?.isNotEmpty == true ? reason! : label,
      child: StatusBadge(label: label, color: color, dense: true),
    );
  }
}
