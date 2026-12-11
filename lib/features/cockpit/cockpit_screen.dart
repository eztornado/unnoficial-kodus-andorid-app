import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/cockpit_validation.dart';
import '../../core/models/usage_overview.dart';
import '../../core/storage/session_controller.dart';

/// Dashboard general: estado de conexión + resumen de consumo del periodo
/// (`GET /usage/tokens/summary`, mismo contrato que la pantalla Uso).
class CockpitScreen extends ConsumerStatefulWidget {
  const CockpitScreen({super.key});

  @override
  ConsumerState<CockpitScreen> createState() => _CockpitScreenState();
}

class _CockpitScreenState extends ConsumerState<CockpitScreen> {
  late Future<UsageOverview?> _usage;
  Future<String?>? _orgName;
  Future<CockpitValidation?>? _validation;

  @override
  void initState() {
    super.initState();
    _usage = _load();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadExtras());
  }

  void _loadExtras() {
    if (!mounted) return; // el postFrameCallback puede ejecutarse tras dispose.
    final orgId = ref.read(sessionProvider).organizationId;
    final api = ref.read(apiClientProvider);
    setState(() {
      _orgName = api?.fetchOrganizationName();
      _validation = (orgId != null && api != null)
          ? api.fetchCockpitValidation(organizationId: orgId)
          : null;
    });
  }

  Future<UsageOverview?> _load() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return null;
    final now = DateTime.now().toUtc();
    final start = now.subtract(const Duration(days: 30));
    String fmt(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    return api.fetchUsageOverview(startDate: fmt(start), endDate: fmt(now));
  }

  void _reload() {
    setState(() => _usage = _load());
    _loadExtras();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Cockpit')),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: Icon(
                  Icons.check_circle_outline,
                  color: theme.colorScheme.primary,
                ),
                title: const Text('Instancia conectada'),
                subtitle: Text(session.baseUrl ?? '—'),
              ),
            ),
            const SizedBox(height: 12),
            // Nombre de la organización + validación de datos del cockpit.
            FutureBuilder<String?>(
              future: _orgName,
              builder: (context, orgSnapshot) {
                // Errores diferenciados del caso "sin datos" para no
                // confundir un fallo de API con falta de configuración
                // (review Kody, PR #14).
                if (orgSnapshot.hasError) {
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        Icons.cloud_off_outlined,
                        color: theme.colorScheme.error,
                      ),
                      title: const Text('No se pudo cargar la organización'),
                      subtitle: Text(
                        orgSnapshot.error.toString(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  );
                }
                final name = orgSnapshot.data;
                return FutureBuilder<CockpitValidation?>(
                  future: _validation,
                  builder: (context, valSnapshot) {
                    if (valSnapshot.hasError) {
                      return Card(
                        child: ListTile(
                          leading: Icon(
                            Icons.cloud_off_outlined,
                            color: theme.colorScheme.error,
                          ),
                          title: Text(name ?? 'Organización'),
                          subtitle: const Text(
                            'Sin validación de datos (error de API)',
                          ),
                        ),
                      );
                    }
                    final validation = valSnapshot.data;
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          validation?.hasData == true
                              ? Icons.verified_outlined
                              : Icons.info_outline,
                          color:
                              validation?.hasData == true
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                        ),
                        title: Text(name ?? 'Organización'),
                        subtitle: Text(
                          valSnapshot.hasError
                              ? 'Sin validación de datos (error de API)'
                              : validation == null
                              ? 'Sin validación de datos'
                              : validation.hasData
                              ? 'Cockpit con datos: '
                                  '${validation.pullRequestsCount ?? 0} PRs analizados'
                              : 'El cockpit aún no tiene datos: conecta '
                                  'repositorios y ejecuta reviews',
                        ),
                      ),
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 16),
            Text(
              'Últimos 30 días',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            FutureBuilder<UsageOverview?>(
              future: _usage,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  );
                }
                final usage = snapshot.data;
                if (snapshot.hasError || usage == null || usage.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Icon(
                            Icons.insights_outlined,
                            size: 40,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            snapshot.hasError
                                ? 'No se pudieron cargar las métricas'
                                : 'Sin actividad de review en el periodo',
                            style: theme.textTheme.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _MiniStat(
                            label: 'Tokens',
                            value: _fmtTokens(usage.totalTokens),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _MiniStat(
                            label: 'Coste',
                            value: '\$${usage.totalCost.toStringAsFixed(2)}',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.query_stats_outlined),
                        title: const Text('Ver detalle de consumo'),
                        subtitle: const Text(
                          'Serie diaria y desglose por modelo',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.go('/usage'),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  String _fmtTokens(int tokens) {
    if (tokens >= 1000000) return '${(tokens / 1000000).toStringAsFixed(1)}M';
    if (tokens >= 1000) return '${(tokens / 1000).toStringAsFixed(1)}k';
    return '$tokens';
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
