import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/usage_overview.dart';
import '../../core/providers/kodus_providers.dart';
import '../../ui/format.dart';
import '../../ui/kodus_colors.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/common.dart';

/// Uso de tokens: consumo y coste de los reviews de Kody por periodo,
/// con serie diaria y desglose por modelo (`GET /usage/tokens/overview`).
class TokenUsageScreen extends ConsumerStatefulWidget {
  const TokenUsageScreen({super.key});

  @override
  ConsumerState<TokenUsageScreen> createState() => _TokenUsageScreenState();
}

class _TokenUsageScreenState extends ConsumerState<TokenUsageScreen> {
  int _days = 30;

  Future<void> _refresh() async {
    ref.invalidate(usageOverviewProvider(_days));
    await ref.read(usageOverviewProvider(_days).future).catchError((_) => null);
  }

  @override
  Widget build(BuildContext context) {
    final usageAsync = ref.watch(usageOverviewProvider(_days));
    final theme = Theme.of(context);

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
                  eyebrow: 'Organización',
                  title: 'Token usage',
                  subtitle:
                      'Consumo de tokens y coste de los reviews de Kody en los últimos $_days días.',
                  actions: [
                    IconButton(
                      tooltip: 'Actualizar',
                      onPressed: _refresh,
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
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SegmentedControl<int>(
                          selected: _days,
                          compact: true,
                          onChanged: (value) => setState(() => _days = value),
                          options: const [
                            SegmentOption(value: 7, label: '7 días'),
                            SegmentOption(value: 30, label: '30 días'),
                            SegmentOption(value: 90, label: '90 días'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (usageAsync.isLoading && !usageAsync.hasValue)
                        const LoadingPanel(rows: 3)
                      else if (usageAsync.hasError && !usageAsync.hasValue)
                        ErrorPanel(
                          message: 'No se pudo cargar el consumo',
                          detail: usageAsync.error.toString(),
                          onRetry: () =>
                              ref.invalidate(usageOverviewProvider(_days)),
                        )
                      else if (usageAsync.valueOrNull == null)
                        const EmptyState(
                          icon: Icons.lock_outline,
                          title: 'Sin sesión configurada',
                          detail:
                              'Conecta tu instancia para consultar el consumo de tokens.',
                        )
                      else if (usageAsync.valueOrNull!.isEmpty)
                        EmptyState(
                          icon: Icons.inbox_outlined,
                          title: 'Sin consumo en los últimos $_days días',
                          detail:
                              'Cuando Kody revise tus repositorios, el consumo aparecerá aquí.',
                          actionLabel: 'Actualizar',
                          onAction: _refresh,
                        )
                      else
                        _UsageBody(usage: usageAsync.valueOrNull!, theme: theme),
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

class _UsageBody extends StatelessWidget {
  const _UsageBody({required this.usage, required this.theme});

  final UsageOverview usage;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final days = usage.daily.isEmpty ? 1 : usage.daily.length;
    final maxTokens = usage.byModel.fold<int>(
      1,
      (m, item) => item.tokens > m ? item.tokens : m,
    );
    final sortedModels = usage.byModel.toList()
      ..sort((a, b) => b.tokens.compareTo(a.tokens));
    final topModel = sortedModels.isEmpty ? '—' : sortedModels.first.model;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveGrid(
          minItemWidth: 170,
          children: [
            StatCard(
              icon: Icons.token_outlined,
              label: 'Tokens totales',
              value: formatTokens(usage.totalTokens),
              accent: KodusColors.accent,
              detail: usage.totalTokens.toString(),
            ),
            StatCard(
              icon: Icons.payments_outlined,
              label: 'Coste total',
              value: formatUsd(usage.totalCost),
              accent: KodusColors.green,
              detail: 'Periodo seleccionado',
            ),
            StatCard(
              icon: Icons.timeline,
              label: 'Media diaria',
              value: formatTokens(usage.totalTokens ~/ days),
              accent: KodusColors.info,
              detail: days == 0 ? null : '$days días con serie',
            ),
            StatCard(
              icon: Icons.smart_toy_outlined,
              label: 'Modelo principal',
              value: topModel,
              accent: KodusColors.secondary,
              detail: '${usage.byModel.length} modelos activos',
            ),
          ],
        ),
        const SizedBox(height: 18),
        const SectionHeader(
          'Consumo diario',
          subtitle: 'Tokens procesados por día',
        ),
        KPanel(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
          child: usage.daily.isEmpty
              ? const EmptyState(
                  icon: Icons.bar_chart_outlined,
                  title: 'Sin serie diaria disponible',
                  compact: true,
                )
              : _DailyChart(daily: usage.daily),
        ),
        const SizedBox(height: 18),
        const SectionHeader(
          'Desglose por modelo',
          subtitle: 'Tokens y coste acumulados',
        ),
        if (usage.byModel.isEmpty)
          const EmptyState(
            icon: Icons.smart_toy_outlined,
            title: 'Sin desglose por modelo',
            compact: true,
          )
        else
          KPanel(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < sortedModels.length; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: i == sortedModels.length - 1 ? 0 : 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: KodusColors.cardLv2,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: KodusColors.border),
                              ),
                              child: const Icon(
                                Icons.smart_toy_outlined,
                                size: 13,
                                color: KodusColors.accent,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                sortedModels[i].model,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: KodusColors.text,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${formatTokens(sortedModels[i].tokens)} · ${formatUsd(sortedModels[i].cost)}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: KodusColors.textSecondary,
                                fontFeatures: kTabularFigures,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        ThinProgress(
                          value: sortedModels[i].tokens / maxTokens,
                          color: KodusColors.accent,
                        ),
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

/// Gráfico de barras de los tokens diarios, con tooltip por día.
class _DailyChart extends StatelessWidget {
  const _DailyChart({required this.daily});

  final List<DailyUsage> daily;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = daily.length <= 30 ? daily : daily.sublist(daily.length - 30);
    final maxTokens = last.fold<int>(
      1,
      (m, d) => d.tokens > m ? d.tokens : m,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 136,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final d in last)
                Expanded(
                  child: Tooltip(
                    message: '${d.date}: ${formatTokens(d.tokens)} tokens',
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      height: (d.tokens / maxTokens * 124)
                          .clamp(2.0, 124.0)
                          .toDouble(),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            KodusColors.accent,
                            KodusColors.accent.withValues(alpha: 0.4),
                          ],
                        ),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              last.first.date,
              style: theme.textTheme.labelSmall?.copyWith(
                color: KodusColors.textDim,
                fontFeatures: kTabularFigures,
              ),
            ),
            const Spacer(),
            Text(
              'máx. ${formatTokens(maxTokens)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: KodusColors.textDim,
                fontFeatures: kTabularFigures,
              ),
            ),
            const Spacer(),
            Text(
              last.last.date,
              style: theme.textTheme.labelSmall?.copyWith(
                color: KodusColors.textDim,
                fontFeatures: kTabularFigures,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
