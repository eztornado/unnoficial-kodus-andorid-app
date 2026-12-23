import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/kody_rule.dart';
import '../../core/storage/session_controller.dart';
import '../../ui/kodus_colors.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/common.dart';
import '../../ui/widgets/filter_sheet.dart';

/// Kody Rules: reglas activas de la organización y catálogo público
/// (Biblioteca) en modo lectura, con el estilo del panel web.
class RulesScreen extends ConsumerStatefulWidget {
  const RulesScreen({super.key});

  @override
  ConsumerState<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends ConsumerState<RulesScreen> {
  String _tab = 'org';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ContentWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ScreenHeader(
                eyebrow: 'Code review',
                title: 'Kody Rules',
                subtitle:
                    'Reglas activas de la organización y catálogo público de reglas de review.',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SegmentedControl<String>(
                    selected: _tab,
                    compact: true,
                    onChanged: (value) => setState(() => _tab = value),
                    options: const [
                      SegmentOption(
                        value: 'org',
                        label: 'Mis reglas',
                        icon: Icons.rule_outlined,
                      ),
                      SegmentOption(
                        value: 'library',
                        label: 'Biblioteca',
                        icon: Icons.local_library_outlined,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _tab == 'org'
              ? const _OrgRulesView()
              : const _LibraryView(),
        ),
      ],
    );
  }
}

String _normalizedSeverity(String? severity) {
  final s = (severity ?? 'medium').toLowerCase();
  return const {'critical', 'high', 'medium', 'low'}.contains(s)
      ? s
      : 'medium';
}

Color _ruleStatusColor(String? status) {
  final s = (status ?? '').toLowerCase();
  return switch (s) {
    'active' || 'enabled' => KodusColors.green,
    'draft' || 'pending' => KodusColors.yellow,
    'disabled' || 'inactive' => KodusColors.red,
    _ => KodusColors.textDim,
  };
}

/// Reglas activas de la organización.
class _OrgRulesView extends ConsumerStatefulWidget {
  const _OrgRulesView();

  @override
  ConsumerState<_OrgRulesView> createState() => _OrgRulesViewState();
}

class _OrgRulesViewState extends ConsumerState<_OrgRulesView> {
  late Future<List<KodyRule>?> _rules;
  String _severityFilter = 'all';

  @override
  void initState() {
    super.initState();
    _rules = _load();
  }

  Future<List<KodyRule>?> _load() {
    final api = ref.read(apiClientProvider);
    if (api == null) return Future.value(null);
    return api.fetchOrgRules();
  }

  Future<void> _refresh() async {
    setState(() => _rules = _load());
    await _rules.catchError((_) => null);
  }

  void _reload() => setState(() => _rules = _load());

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: KodusColors.accent,
      backgroundColor: KodusColors.cardLv2,
      onRefresh: _refresh,
      child: FutureBuilder<List<KodyRule>?>(
        future: _rules,
        builder: (context, snapshot) {
          final loaded = snapshot.data;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              ContentWidth(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (snapshot.connectionState ==
                              ConnectionState.waiting &&
                          !snapshot.hasData)
                        const LoadingPanel(rows: 4)
                      else if (snapshot.hasError && !snapshot.hasData)
                        ErrorPanel(
                          message: 'No se pudieron cargar las reglas',
                          detail: snapshot.error.toString(),
                          onRetry: _reload,
                        )
                      else if (loaded == null)
                        const EmptyState(
                          icon: Icons.lock_outline,
                          title: 'Sin sesión configurada',
                          detail:
                              'Conecta tu instancia para consultar las reglas de la organización.',
                        )
                      else if (loaded.isEmpty)
                        const EmptyState(
                          icon: Icons.rule_outlined,
                          title: 'Sin reglas configuradas',
                          detail:
                              'Crea reglas en lenguaje natural desde el panel web o instálalas desde la Biblioteca.',
                        )
                      else ...[
                        _RulesSummary(rules: loaded),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final entry in <String, String>{
                                'all': 'Todas',
                                'critical': 'Critical',
                                'high': 'High',
                                'medium': 'Medium',
                                'low': 'Low',
                              }.entries)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: PulseChip(
                                    label: entry.value,
                                    value: entry.key == 'all'
                                        ? loaded.length
                                        : loaded
                                              .where(
                                                (r) =>
                                                    _normalizedSeverity(
                                                      r.severity,
                                                    ) ==
                                                    entry.key,
                                              )
                                              .length,
                                    active: _severityFilter == entry.key,
                                    color: entry.key == 'all'
                                        ? KodusColors.text
                                        : KodusColors.severity(entry.key),
                                    onTap: () => setState(
                                      () => _severityFilter = entry.key,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (final rule in loaded.where(
                          (r) =>
                              _severityFilter == 'all' ||
                              _normalizedSeverity(r.severity) ==
                                  _severityFilter,
                        ))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 7),
                            child: _RuleCard(rule: rule),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RulesSummary extends StatelessWidget {
  const _RulesSummary({required this.rules});

  final List<KodyRule> rules;

  @override
  Widget build(BuildContext context) {
    int count(String severity) => rules
        .where((r) => _normalizedSeverity(r.severity) == severity)
        .length;
    final active = rules
        .where((r) => (r.status ?? '').toLowerCase() == 'active')
        .length;
    return ResponsiveGrid(
      minItemWidth: 120,
      maxColumns: 4,
      children: [
        StatCard(
          icon: Icons.rule_outlined,
          label: 'Reglas',
          value: '${rules.length}',
          detail: active > 0 ? '$active activas' : null,
        ),
        StatCard(
          icon: Icons.report_outlined,
          label: 'Critical',
          value: '${count('critical')}',
          accent: KodusColors.severity('critical'),
        ),
        StatCard(
          icon: Icons.report_outlined,
          label: 'High',
          value: '${count('high')}',
          accent: KodusColors.severity('high'),
        ),
        StatCard(
          icon: Icons.report_outlined,
          label: 'Medium · Low',
          value: '${count('medium') + count('low')}',
          accent: KodusColors.severity('medium'),
        ),
      ],
    );
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({required this.rule});

  final KodyRule rule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final severity = _normalizedSeverity(rule.severity);
    final color = KodusColors.severity(severity);
    final status = rule.status;
    return ExpandablePanel(
      leading: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Icon(Icons.rule_outlined, size: 15, color: color),
      ),
      title: Text(
        rule.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: KodusColors.text,
          fontWeight: FontWeight.w600,
          height: 1.3,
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
            if (status != null && status.isNotEmpty)
              StatusBadge(
                label: status,
                color: _ruleStatusColor(status),
                dense: true,
              ),
            if (rule.path != null && rule.path!.isNotEmpty)
              MetaChip(icon: Icons.folder_outlined, label: rule.path!),
            if (rule.scope != null && rule.scope!.isNotEmpty)
              MetaChip(icon: Icons.layers_outlined, label: rule.scope!),
          ],
        ),
      ),
      children: [
        if (rule.rule.isNotEmpty)
          SelectableText(
            rule.rule,
            style: theme.textTheme.bodySmall?.copyWith(
              color: KodusColors.textSecondary,
              height: 1.45,
            ),
          ),
        if (rule.path != null && rule.path!.isNotEmpty) ...[
          const SizedBox(height: 8),
          KeyValueRow(
            label: 'Ruta',
            value: rule.path!,
            icon: Icons.description_outlined,
            monospace: true,
          ),
        ],
        if (rule.scope != null && rule.scope!.isNotEmpty)
          KeyValueRow(
            label: 'Ámbito',
            value: rule.scope!,
            icon: Icons.layers_outlined,
          ),
        if (rule.id != 'unknown') ...[
          const SizedBox(height: 6),
          Text(
            'ID · ${rule.id}',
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

/// Catálogo público de la Biblioteca, paginado.
class _LibraryView extends ConsumerStatefulWidget {
  const _LibraryView();

  @override
  ConsumerState<_LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends ConsumerState<_LibraryView> {
  final List<LibraryRule> _rules = [];
  int _page = 1;
  int _totalPages = 1;
  int _totalItems = 0;
  bool _loading = true;
  Object? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _loadMore(reset: true);
  }

  Future<void> _loadMore({bool reset = false}) async {
    // Guard de concurrencia: dos "Cargar más" rápidos duplicarían reglas
    // (review Kody, PR #11). El reset siempre pasa para poder reintentar,
    // pero invalida cualquier petición en vuelo mediante _requestId para que
    // un pull-to-refresh no mezcle páginas de dos cargas paralelas.
    if (_loading && !reset) return;
    final requestId = ++_requestId;
    final api = ref.read(apiClientProvider);
    if (api == null) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        if (reset) {
          _rules.clear();
          _page = 1;
          _totalPages = 1;
          _totalItems = 0;
        }
        _loading = false;
        _error = 'Sin sesión configurada';
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      if (reset) {
        _rules.clear();
        _page = 1;
        _totalPages = 1;
        _totalItems = 0;
      }
      _error = null;
      _loading = true;
    });
    try {
      final page = await api.fetchLibraryRules(page: _page);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _rules.addAll(page.rules);
        _totalPages = page.totalPages;
        _totalItems = page.totalItems;
        // _page NO se sobrescribe con la respuesta: el avance lo decide el
        // handler (evita repetir/saltar páginas si la API numera distinto,
        // review Kody, PR #11).
        _loading = false;
      });
    } catch (e) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        if (!reset && _page > 1) _page -= 1; // permite reintentar la página.
        _error = e;
        _loading = false;
      });
    }
  }

  void _retry() => _loadMore(reset: true);

  void _nextPage() {
    if (_loading || _page >= _totalPages) return;
    setState(() => _page += 1);
    _loadMore();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RefreshIndicator(
      color: KodusColors.accent,
      backgroundColor: KodusColors.cardLv2,
      onRefresh: () => _loadMore(reset: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          ContentWidth(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_rules.isEmpty && _loading && _error == null)
                    const LoadingPanel(rows: 5)
                  else if (_rules.isEmpty && _error != null)
                    ErrorPanel(
                      message: 'No se pudo cargar la Biblioteca',
                      detail: _error.toString(),
                      onRetry: _retry,
                    )
                  else if (_rules.isEmpty)
                    const EmptyState(
                      icon: Icons.local_library_outlined,
                      title: 'Biblioteca vacía',
                      detail:
                          'No hay reglas públicas disponibles en esta instancia.',
                    )
                  else ...[
                    Row(
                      children: [
                        MetaChip(
                          icon: Icons.local_library_outlined,
                          label:
                              '${_totalItems > 0 ? _totalItems : _rules.length} reglas',
                        ),
                        const SizedBox(width: 6),
                        MetaChip(
                          icon: Icons.menu_book_outlined,
                          label: 'Página $_page de $_totalPages',
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final rule in _rules)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: _LibraryRuleCard(rule: rule),
                      ),
                    if (_hasMore || _loading)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Center(
                          child: _loading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : OutlinedButton.icon(
                                  onPressed: _nextPage,
                                  icon: const Icon(Icons.expand_more, size: 16),
                                  label: const Text('Cargar más'),
                                ),
                        ),
                      ),
                    if (_error != null && _rules.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Error al cargar la página: $_error',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: KodusColors.red,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool get _hasMore => _page < _totalPages;
}

class _LibraryRuleCard extends StatelessWidget {
  const _LibraryRuleCard({required this.rule});

  final LibraryRule rule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final severity = _normalizedSeverity(rule.severity);
    final color = KodusColors.severity(severity);
    return ExpandablePanel(
      leading: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Icon(Icons.local_library_outlined, size: 15, color: color),
      ),
      title: Text(
        rule.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: KodusColors.text,
          fontWeight: FontWeight.w600,
          height: 1.3,
        ),
      ),
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.thumb_up_outlined,
                size: 12,
                color: KodusColors.green,
              ),
              const SizedBox(width: 3),
              Text(
                '${rule.positiveCount}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: KodusColors.green,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.thumb_down_outlined,
                size: 12,
                color: KodusColors.red,
              ),
              const SizedBox(width: 3),
              Text(
                '${rule.negativeCount}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: KodusColors.red,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ],
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SeverityBadge(severity: severity, dense: true),
            if (rule.language != null && rule.language!.isNotEmpty)
              MetaChip(icon: Icons.code, label: rule.language!),
            if (rule.scope != null && rule.scope!.isNotEmpty)
              MetaChip(icon: Icons.layers_outlined, label: rule.scope!),
            for (final bucket in rule.buckets.take(3))
              MetaChip(icon: Icons.sell_outlined, label: bucket),
          ],
        ),
      ),
      children: [
        if (rule.rule.isNotEmpty)
          SelectableText(
            rule.rule,
            style: theme.textTheme.bodySmall?.copyWith(
              color: KodusColors.textSecondary,
              height: 1.45,
            ),
          ),
        if (rule.whyImportant != null && rule.whyImportant!.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: KodusColors.cardLv2,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: KodusColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'POR QUÉ IMPORTA',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: KodusColors.textDim,
                    letterSpacing: 1.0,
                    fontWeight: FontWeight.w700,
                    fontSize: 9.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  rule.whyImportant!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: KodusColors.textSecondary,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (rule.goodExample != null && rule.goodExample!.isNotEmpty) ...[
          const SizedBox(height: 10),
          CodeBlock(
            label: 'Ejemplo correcto',
            code: rule.goodExample!,
            color: KodusColors.green,
          ),
        ],
        if (rule.badExample != null && rule.badExample!.isNotEmpty) ...[
          const SizedBox(height: 8),
          CodeBlock(
            label: 'Ejemplo incorrecto',
            code: rule.badExample!,
            color: KodusColors.red,
          ),
        ],
        if (rule.id != 'unknown') ...[
          const SizedBox(height: 8),
          Text(
            'ID · ${rule.id}',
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
