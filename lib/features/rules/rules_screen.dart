import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/kody_rule.dart';
import '../../core/storage/session_controller.dart';

/// Biblioteca de reglas de review: reglas activas de la organización y
/// catálogo público (Kody Rules), en modo lectura.
class RulesScreen extends ConsumerStatefulWidget {
  const RulesScreen({super.key});

  @override
  ConsumerState<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends ConsumerState<RulesScreen> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Reglas de review'),
          bottom: const TabBar(
            tabs: [Tab(text: 'Mis reglas'), Tab(text: 'Biblioteca')],
          ),
        ),
        body: const TabBarView(
          children: [_OrgRulesView(), _LibraryView()],
        ),
      ),
    );
  }
}

/// Reglas activas de la organización.
class _OrgRulesView extends ConsumerStatefulWidget {
  const _OrgRulesView();

  @override
  ConsumerState<_OrgRulesView> createState() => _OrgRulesViewState();
}

class _OrgRulesViewState extends ConsumerState<_OrgRulesView> {
  late Future<List<KodyRule>?> _rules;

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

  void _reload() => setState(() => _rules = _load());

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async => _reload(),
      child: FutureBuilder<List<KodyRule>?>(
        future: _rules,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _RulesMessage(
              icon: Icons.cloud_off_outlined,
              message: 'No se pudieron cargar las reglas',
              detail: snapshot.error.toString(),
              onRetry: _reload,
            );
          }
          final rules = snapshot.data ?? const <KodyRule>[];
          if (rules.isEmpty) {
            return _RulesMessage(
              icon: Icons.rule_outlined,
              message: 'Sin reglas configuradas',
              detail: 'Crea reglas en lenguaje natural desde el panel web '
                  'o instálalas desde la Biblioteca.',
            );
          }
          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: rules.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final r = rules[i];
              return ExpansionTile(
                shape: const Border(),
                leading: _SeverityIcon(severity: r.severity),
                title: Text(
                  r.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    if (r.path != null && r.path!.isNotEmpty) r.path!,
                    if (r.status != null) r.status!,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(r.rule, style: Theme.of(context).textTheme.bodySmall),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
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
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _loadMore(reset: true);
  }

  Future<void> _loadMore({bool reset = false}) async {
    // Guard de concurrencia: dos "Cargar más" rápidos o un retry durante
    // una carga duplicarían reglas (review Kody, PR #11). El reset siempre
    // pasa para poder reintentar.
    if (_loading && !reset) return;
    final api = ref.read(apiClientProvider);
    if (api == null) {
      if (!mounted) return;
      setState(() {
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
      }
      _error = null;
      _loading = true;
    });
    try {
      final page = await api.fetchLibraryRules(page: _page);
      if (!mounted) return;
      setState(() {
        _rules.addAll(page.rules);
        _totalPages = page.totalPages;
        // _page NO se sobrescribe con la respuesta: el avance lo decide el
        // handler (evita repetir/saltar páginas si la API numera distinto,
        // review Kody, PR #11).
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (!reset && _page > 1) _page -= 1; // permite reintentar la página.
        _error = e;
        _loading = false;
      });
    }
  }

  void _retry() => _loadMore(reset: true);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_rules.isEmpty && _loading && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_rules.isEmpty && _error != null) {
      return _RulesMessage(
        icon: Icons.cloud_off_outlined,
        message: 'No se pudo cargar la Biblioteca',
        detail: _error.toString(),
        onRetry: _retry,
      );
    }
    if (_rules.isEmpty) {
      return _RulesMessage(
        icon: Icons.local_library_outlined,
        message: 'Biblioteca vacía',
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _rules.length + (_hasMore || _loading ? 1 : 0),
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        if (i >= _rules.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : FilledButton.tonal(
                      onPressed: () {
                        // Guard + incremento solo en el handler
                        // (review Kody, PR #11).
                        if (_loading || _page >= _totalPages) return;
                        setState(() => _page += 1);
                        _loadMore();
                      },
                      child: const Text('Cargar más'),
                    ),
            ),
          );
        }
        final r = _rules[i];
        return ExpansionTile(
          shape: const Border(),
          leading: _SeverityIcon(severity: r.severity),
          title: Text(
            r.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                if (r.language != null)
                  Text(r.language!, style: theme.textTheme.labelSmall),
                const Spacer(),
                Icon(Icons.thumb_up_outlined, size: 14),
                const SizedBox(width: 4),
                Text('${r.positiveCount}', style: theme.textTheme.labelSmall),
                const SizedBox(width: 8),
                Icon(Icons.thumb_down_outlined, size: 14),
                const SizedBox(width: 4),
                Text('${r.negativeCount}', style: theme.textTheme.labelSmall),
              ],
            ),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.rule, style: theme.textTheme.bodySmall),
                  if (r.whyImportant != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Por qué importa: ${r.whyImportant!}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                  if (r.goodExample != null) ...[
                    const SizedBox(height: 8),
                    Text('✅ Bien:', style: theme.textTheme.labelMedium),
                    Text(r.goodExample!, style: theme.textTheme.bodySmall),
                  ],
                  if (r.badExample != null) ...[
                    const SizedBox(height: 8),
                    Text('❌ Mal:', style: theme.textTheme.labelMedium),
                    Text(r.badExample!, style: theme.textTheme.bodySmall),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  bool get _hasMore => _page < _totalPages;
}

class _SeverityIcon extends StatelessWidget {
  const _SeverityIcon({required this.severity});

  final String? severity;

  @override
  Widget build(BuildContext context) {
    final s = (severity ?? 'medium').toLowerCase();
    final color = switch (s) {
      'critical' => Colors.red,
      'high' => Colors.orange,
      'low' => Colors.blueGrey,
      _ => Colors.amber.shade700,
    };
    return Icon(Icons.rule_outlined, color: color);
  }
}

class _RulesMessage extends StatelessWidget {
  const _RulesMessage({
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
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Card(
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
          ),
        ),
      ],
    );
  }
}
