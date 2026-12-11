import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/usage_overview.dart';
import '../../core/storage/session_controller.dart';

/// Pantalla "Uso": consumo de tokens y coste de los reviews de Kody
/// (`GET /usage/tokens/overview`), últimos 30 días.
class TokenUsageScreen extends ConsumerStatefulWidget {
  const TokenUsageScreen({super.key});

  @override
  ConsumerState<TokenUsageScreen> createState() => _TokenUsageScreenState();
}

class _TokenUsageScreenState extends ConsumerState<TokenUsageScreen> {
  late Future<UsageOverview?> _usage;

  @override
  void initState() {
    super.initState();
    _usage = _load();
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
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Uso de tokens · 30 días')),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: FutureBuilder<UsageOverview?>(
          future: _usage,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _UsageMessageCard(
                icon: Icons.cloud_off_outlined,
                message: 'No se pudo cargar el consumo',
                detail: snapshot.error.toString(),
                onRetry: _reload,
              );
            }
            final usage = snapshot.data;
            if (usage == null) {
              return const _UsageMessageCard(
                icon: Icons.lock_outline,
                message: 'Sin sesión configurada',
              );
            }
            if (usage.isEmpty) {
              return _UsageMessageCard(
                icon: Icons.inbox_outlined,
                message: 'Sin consumo en los últimos 30 días',
                detail: 'Cuando Kody revise PRs, el consumo aparecerá aquí.',
                onRetry: _reload,
              );
            }
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        icon: Icons.token_outlined,
                        label: 'Tokens',
                        value: _formatTokens(usage.totalTokens),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatCard(
                        icon: Icons.payments_outlined,
                        label: 'Coste',
                        value: '\$${usage.totalCost.toStringAsFixed(2)}',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (usage.daily.isNotEmpty) ...[
                  Text(
                    'Consumo diario',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _DailyChart(daily: usage.daily),
                  const SizedBox(height: 16),
                ],
                if (usage.byModel.isNotEmpty) ...[
                  Text(
                    'Por modelo',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final m in usage.byModel)
                    ListTile(
                      leading: const Icon(Icons.smart_toy_outlined),
                      title: Text(m.model),
                      subtitle: Text(_formatTokens(m.tokens)),
                      trailing: Text(
                        '\$${m.cost.toStringAsFixed(2)}',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  String _formatTokens(int tokens) {
    if (tokens >= 1000000) {
      return '${(tokens / 1000000).toStringAsFixed(1)}M';
    }
    if (tokens >= 1000) {
      return '${(tokens / 1000).toStringAsFixed(1)}k';
    }
    return '$tokens';
  }
}

/// Gráfico de barras simple (sin dependencias externas) de los últimos N días.
class _DailyChart extends StatelessWidget {
  const _DailyChart({required this.daily});

  final List<DailyUsage> daily;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = daily.length <= 30 ? daily : daily.sublist(daily.length - 30);
    final maxTokens = last.fold<int>(1, (m, d) => d.tokens > m ? d.tokens : m);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          height: 96,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final d in last)
                Expanded(
                  child: Tooltip(
                    message: '${d.date}: ${d.tokens} tokens',
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      height:
                          (d.tokens / maxTokens * 88).clamp(2.0, 88.0).toDouble(),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.icon, required this.label, required this.value});

  final IconData icon;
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
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(height: 8),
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

class _UsageMessageCard extends StatelessWidget {
  const _UsageMessageCard({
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
