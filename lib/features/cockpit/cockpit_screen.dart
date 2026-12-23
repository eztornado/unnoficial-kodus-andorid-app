import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/cockpit_validation.dart';
import '../../core/models/pull_request.dart';
import '../../core/models/usage_overview.dart';
import '../../core/providers/kodus_providers.dart';
import '../../core/storage/session_controller.dart';
import '../../ui/format.dart';
import '../../ui/kodus_colors.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/common.dart';

/// Cockpit: pulso diario de reviews, validación de la instancia y consumo
/// reciente de Kody, replicando el dashboard del panel web.
class CockpitScreen extends ConsumerWidget {
  const CockpitScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(organizationNameProvider);
    ref.invalidate(cockpitValidationProvider);
    ref.invalidate(reviewStatsProvider);
    ref.invalidate(usageOverviewProvider(30));
    await Future.wait([
      ref.read(reviewStatsProvider.future).catchError(
        (_) => const PullRequestStats(),
      ),
      ref.read(usageOverviewProvider(30).future).catchError((_) => null),
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final theme = Theme.of(context);
    final orgAsync = ref.watch(organizationNameProvider);
    final validationAsync = ref.watch(cockpitValidationProvider);
    final statsAsync = ref.watch(reviewStatsProvider);
    final usageAsync = ref.watch(usageOverviewProvider(30));

    final orgName = orgAsync.valueOrNull;
    final validation = validationAsync.valueOrNull;
    final stats = statsAsync.valueOrNull;
    final usage = usageAsync.valueOrNull;

    return RefreshIndicator(
      color: KodusColors.accent,
      backgroundColor: KodusColors.cardLv2,
      onRefresh: () => _refresh(ref),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ScreenHeader(
                  eyebrow: 'Panel',
                  title: 'Cockpit',
                  subtitle:
                      'Estado de tu instancia, pulso diario de reviews y consumo de Kody.',
                  actions: [
                    IconButton(
                      tooltip: 'Actualizar',
                      onPressed: () => _refresh(ref),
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
                      _ConnectionPanel(
                        session: session,
                        orgName: orgName,
                        orgLoading:
                            orgAsync.isLoading && !orgAsync.hasValue,
                        orgError: orgAsync.hasError
                            ? orgAsync.error?.toString()
                            : null,
                        validation: validation,
                        validationLoading:
                            validationAsync.isLoading &&
                            !validationAsync.hasValue,
                        validationError: validationAsync.hasError
                            ? validationAsync.error?.toString()
                            : null,
                      ),
                      const SizedBox(height: 18),
                      SectionHeader(
                        'Pulso de reviews',
                        subtitle: 'Actividad de Kody en tus pull requests',
                        trailing: TextButton(
                          onPressed: () => context.go('/reviews'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('Ver Reviews'),
                        ),
                      ),
                      if (statsAsync.isLoading && !statsAsync.hasValue)
                        const LoadingPanel(rows: 1)
                      else if (statsAsync.hasError && !statsAsync.hasValue)
                        ErrorPanel(
                          message: 'No se pudo cargar el pulso de reviews',
                          detail: statsAsync.error.toString(),
                          onRetry: () => ref.invalidate(reviewStatsProvider),
                          compact: true,
                        )
                      else
                        ResponsiveGrid(
                          minItemWidth: 185,
                          children: [
                            StatCard(
                              icon: Icons.fact_check_outlined,
                              label: 'Reviewed today',
                              value: '${stats?.reviewedToday ?? 0}',
                              accent: KodusColors.accent,
                              detail: 'Ejecuciones de hoy',
                              onTap: () => context.go('/reviews'),
                            ),
                            StatCard(
                              icon: Icons.warning_amber_rounded,
                              label: 'Needs attention',
                              value: '${stats?.needsAttention ?? 0}',
                              accent: KodusColors.orange,
                              detail: 'Requieren revisión',
                              onTap: () => context.go('/reviews'),
                            ),
                            StatCard(
                              icon: Icons.error_outline,
                              label: 'Errored today',
                              value: '${stats?.erroredToday ?? 0}',
                              accent: KodusColors.red,
                              detail: 'Fallos de ejecución',
                              onTap: () => context.go('/reviews'),
                            ),
                            StatCard(
                              icon: Icons.hourglass_top_outlined,
                              label: 'Awaiting review',
                              value: '${stats?.awaitingReview ?? 0}',
                              accent: KodusColors.info,
                              detail: 'En cola o en progreso',
                              onTap: () => context.go('/reviews'),
                            ),
                          ],
                        ),
                      if (stats != null && stats.totalExecutions > 0) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 14,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            MetaChip(
                              icon: Icons.layers_outlined,
                              label:
                                  '${stats.distinctPrs} reviews distintas · ${stats.totalExecutions} runs',
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 18),
                      SectionHeader(
                        'Consumo · últimos 30 días',
                        subtitle: 'Tokens y coste de los reviews de Kody',
                        trailing: TextButton(
                          onPressed: () => context.go('/usage'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('Ver detalle'),
                        ),
                      ),
                      if (usageAsync.isLoading && !usageAsync.hasValue)
                        const LoadingPanel(rows: 1)
                      else if (usageAsync.hasError && !usageAsync.hasValue)
                        ErrorPanel(
                          message: 'No se pudieron cargar las métricas',
                          detail: usageAsync.error.toString(),
                          onRetry: () =>
                              ref.invalidate(usageOverviewProvider(30)),
                          compact: true,
                        )
                      else if (usage == null || usage.isEmpty)
                        EmptyState(
                          icon: Icons.insights_outlined,
                          title: 'Sin actividad de review en el periodo',
                          detail:
                              'Cuando Kody revise tus repositorios, el consumo se reflejará aquí.',
                          compact: true,
                        )
                      else
                        KPanel(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ResponsiveGrid(
                                minItemWidth: 150,
                                maxColumns: 4,
                                children: [
                                  MiniMetric(
                                    label: 'Tokens',
                                    value: formatTokens(usage.totalTokens),
                                    color: KodusColors.accent,
                                  ),
                                  MiniMetric(
                                    label: 'Coste',
                                    value: formatUsd(usage.totalCost),
                                  ),
                                  MiniMetric(
                                    label: 'Media diaria',
                                    value:
                                        '${formatTokens(usage.totalTokens ~/ 30)} tok',
                                  ),
                                  MiniMetric(
                                    label: 'Modelos',
                                    value: '${usage.byModel.length}',
                                    color: KodusColors.secondary,
                                  ),
                                ],
                              ),
                              if (usage.daily.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                _SparkBars(daily: usage.daily),
                              ],
                              if (usage.byModel.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                const Divider(color: KodusColors.border),
                                const SizedBox(height: 8),
                                for (final model in usage.byModel.take(3))
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.smart_toy_outlined,
                                          size: 13,
                                          color: KodusColors.textDim,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            model.model,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: KodusColors.text,
                                                ),
                                          ),
                                        ),
                                        Text(
                                          '${formatTokens(model.tokens)} · ${formatUsd(model.cost)}',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: KodusColors.textSecondary,
                                                fontFeatures: kTabularFigures,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      const SizedBox(height: 18),
                      const SectionHeader('Explorar'),
                      ResponsiveGrid(
                        minItemWidth: 210,
                        maxColumns: 4,
                        children: [
                          _ShortcutTile(
                            icon: Icons.rate_review_outlined,
                            title: 'Reviews',
                            subtitle: 'Ejecuciones y sugerencias por PR',
                            onTap: () => context.go('/reviews'),
                          ),
                          _ShortcutTile(
                            icon: Icons.bug_report_outlined,
                            title: 'Issues',
                            subtitle: 'Hallazgos de seguridad y calidad',
                            onTap: () => context.go('/issues'),
                          ),
                          _ShortcutTile(
                            icon: Icons.menu_book_outlined,
                            title: 'Kody Rules',
                            subtitle: 'Reglas activas y biblioteca',
                            onTap: () => context.go('/rules'),
                          ),
                          _ShortcutTile(
                            icon: Icons.shield_outlined,
                            title: 'Deep scan',
                            subtitle: 'Escaneos profundos de seguridad',
                            badge: 'ALPHA',
                            onTap: () => context.go('/deep-scan'),
                          ),
                          _ShortcutTile(
                            icon: Icons.folder_copy_outlined,
                            title: 'Repositorios',
                            subtitle: 'Equipos y repos conectados',
                            onTap: () => context.go('/organization'),
                          ),
                          _ShortcutTile(
                            icon: Icons.auto_awesome_outlined,
                            title: 'AI providers',
                            subtitle: 'Configuración BYOK y prueba de claves',
                            onTap: () => context.go('/byok'),
                          ),
                          _ShortcutTile(
                            icon: Icons.query_stats_outlined,
                            title: 'Token usage',
                            subtitle: 'Consumo diario y por modelo',
                            onTap: () => context.go('/usage'),
                          ),
                          _ShortcutTile(
                            icon: Icons.settings_outlined,
                            title: 'Settings',
                            subtitle: 'Instancia, notificaciones y sesión',
                            onTap: () => context.go('/settings'),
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

class _ConnectionPanel extends StatelessWidget {
  const _ConnectionPanel({
    required this.session,
    this.orgName,
    this.orgLoading = false,
    this.orgError,
    this.validation,
    this.validationLoading = false,
    this.validationError,
  });

  final SessionState session;
  final String? orgName;
  final bool orgLoading;
  final String? orgError;
  final CockpitValidation? validation;
  final bool validationLoading;
  final String? validationError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connected = session.isAuthenticated;
    if (orgError != null) {
      return ErrorPanel(
        message: 'No se pudo cargar la organización',
        detail: orgError,
        compact: true,
      );
    }
    final validationOk = validation?.hasData == true;
    final host = session.baseUrl == null
        ? null
        : Uri.tryParse(session.baseUrl!)?.host ?? session.baseUrl;

    return KPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: connected
                      ? KodusColors.green.withValues(alpha: 0.12)
                      : KodusColors.cardLv2,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: connected
                        ? KodusColors.green.withValues(alpha: 0.3)
                        : KodusColors.border,
                  ),
                ),
                child: Icon(
                  connected
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_off_outlined,
                  size: 17,
                  color: connected ? KodusColors.green : KodusColors.textDim,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      orgLoading
                          ? 'Cargando organización…'
                          : (orgName ?? 'Organización Kodus'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: KodusColors.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      session.baseUrl ?? 'Sin instancia configurada',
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
              const SizedBox(width: 8),
              StatusBadge(
                label: connected ? 'Conectada' : 'Sin conexión',
                color: connected ? KodusColors.green : KodusColors.red,
                dense: true,
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: KodusColors.border),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                validationError != null
                    ? Icons.cloud_off_outlined
                    : validationOk
                    ? Icons.verified_outlined
                    : Icons.info_outline,
                size: 15,
                color: validationError != null
                    ? KodusColors.red
                    : validationOk
                    ? KodusColors.green
                    : KodusColors.textDim,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  validationError != null
                      ? 'Sin validación de datos (error de API)'
                      : validationLoading
                      ? 'Comprobando datos del cockpit…'
                      : validation == null
                      ? 'Sin validación de datos para esta organización'
                      : validationOk
                      ? 'Cockpit con datos · ${validation!.pullRequestsCount ?? 0} pull requests analizados'
                      : 'El cockpit aún no tiene datos: conecta repositorios y ejecuta reviews.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: KodusColors.textSecondary,
                  ),
                ),
              ),
              if (host != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: MetaChip(icon: Icons.dns_outlined, label: host),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SparkBars extends StatelessWidget {
  const _SparkBars({required this.daily});

  final List<DailyUsage> daily;

  @override
  Widget build(BuildContext context) {
    final last = daily.length <= 30 ? daily : daily.sublist(daily.length - 30);
    final maxTokens = last.fold<int>(
      1,
      (m, d) => d.tokens > m ? d.tokens : m,
    );
    return SizedBox(
      height: 58,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final d in last)
            Expanded(
              child: Tooltip(
                message: '${d.date}: ${formatTokens(d.tokens)} tokens',
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  height: ((d.tokens / maxTokens) * 54)
                      .clamp(2.0, 54.0)
                      .toDouble(),
                  decoration: BoxDecoration(
                    color: KodusColors.accent.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return KPanel(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: KodusColors.accentSoft,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: KodusColors.accent.withValues(alpha: 0.25),
              ),
            ),
            child: Icon(icon, size: 15, color: KodusColors.accent),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: KodusColors.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: KodusColors.orange.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          badge!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: KodusColors.orange,
                            fontSize: 8,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: KodusColors.textDim,
                    height: 1.35,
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
