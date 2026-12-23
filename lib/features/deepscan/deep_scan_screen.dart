import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/security_scan.dart';
import '../../core/providers/kodus_providers.dart';
import '../../ui/format.dart';
import '../../ui/kodus_colors.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/common.dart';
import '../../ui/widgets/filter_sheet.dart';

/// Deep scan (ALPHA): escaneos profundos de seguridad por repositorio,
/// en modo lectura y con el lenguaje visual del panel web.
class DeepScanScreen extends ConsumerStatefulWidget {
  const DeepScanScreen({super.key});

  @override
  ConsumerState<DeepScanScreen> createState() => _DeepScanScreenState();
}

class _DeepScanScreenState extends ConsumerState<DeepScanScreen> {
  static const _all = '__all__';
  static const _statuses = [
    'queued',
    'running',
    'completed',
    'stopped_by_budget',
    'failed',
    'cancelled',
  ];

  final _searchController = TextEditingController();
  String? _status;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(securityScansProvider);
    try {
      await ref.read(securityScansProvider.future);
    } catch (_) {
      // El error queda reflejado en el AsyncValue del proveedor.
    }
  }

  String _statusLabel(String s) => switch (s) {
    'queued' => 'En cola',
    'running' => 'Ejecutando',
    'completed' => 'Completado',
    'stopped_by_budget' => 'Detenido por presupuesto',
    'failed' => 'Fallido',
    'cancelled' => 'Cancelado',
    _ => s,
  };

  Future<void> _pickStatus() async {
    final result = await showOptionSheet<String>(
      context: context,
      title: 'Estado del escaneo',
      selected: _status ?? _all,
      options: [
        const SheetOption(
          value: _all,
          label: 'Cualquier estado',
          icon: Icons.all_inclusive,
        ),
        for (final s in _statuses)
          SheetOption(
            value: s,
            label: _statusLabel(s),
            icon: Icons.shield_outlined,
            color: KodusColors.status(s),
          ),
      ],
    );
    if (result == null || !mounted) return;
    setState(() => _status = result == _all ? null : result);
  }

  @override
  Widget build(BuildContext context) {
    final scansAsync = ref.watch(securityScansProvider);
    final rawQuery = _searchController.text.trim();
    final query = rawQuery.toLowerCase();

    return RefreshIndicator(
      color: KodusColors.accent,
      backgroundColor: KodusColors.cardLv2,
      onRefresh: _refresh,
      child: Builder(
        builder: (context) {
          final scans = scansAsync.valueOrNull;
          final visible = scans
              ?.where((scan) {
                if (_status != null && scan.status.toLowerCase() != _status) {
                  return false;
                }
                if (query.isEmpty) return true;
                return scan.repository.toLowerCase().contains(query);
              })
              .toList();

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ScreenHeader(
                      eyebrow: 'Producto · ALPHA',
                      title: 'Deep scan',
                      count: visible == null ? null : '${visible.length}',
                      subtitle:
                          'Escaneos profundos de seguridad sobre tus repositorios, con progreso, hallazgos y gasto.',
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
                          if (scans != null && scans.isNotEmpty) ...[
                            _ScanSummaryGrid(scans: scans),
                            const SizedBox(height: 12),
                          ],
                          TextField(
                            controller: _searchController,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: 'Buscar por repositorio…',
                              prefixIcon: const Icon(Icons.search, size: 17),
                              suffixIcon: _searchController.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Limpiar búsqueda',
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {});
                                      },
                                      icon: const Icon(Icons.close, size: 16),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              FilterButton(
                                label: _status == null
                                    ? 'Estado'
                                    : _statusLabel(_status!),
                                icon: Icons.shield_outlined,
                                active: _status != null,
                                onTap: _pickStatus,
                              ),
                              if (_status != null)
                                ActiveFilterChip(
                                  label: _statusLabel(_status!),
                                  onRemove: () =>
                                      setState(() => _status = null),
                                ),
                              if (query.isNotEmpty)
                                ActiveFilterChip(
                                  label: 'Búsqueda: $rawQuery',
                                  onRemove: () {
                                    _searchController.clear();
                                    setState(() {});
                                  },
                                ),
                              if (_status != null || query.isNotEmpty)
                                TextButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _status = null);
                                  },
                                  child: const Text('Limpiar filtros'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (scansAsync.isLoading && !scansAsync.hasValue)
                            const LoadingPanel(rows: 4)
                          else if (scansAsync.hasError && !scansAsync.hasValue)
                            ErrorPanel(
                              message: 'No se pudieron cargar los escaneos',
                              detail: scansAsync.error.toString(),
                              onRetry: _refresh,
                            )
                          else if (scans == null)
                            EmptyState(
                              icon: Icons.lock_outline,
                              title: 'Sin sesión configurada',
                              detail:
                                  'Cuando la app esté conectada a la instancia, los escaneos aparecerán aquí.',
                              actionLabel: 'Reintentar',
                              onAction: _refresh,
                            )
                          else if (scans.isEmpty)
                            const EmptyState(
                              icon: Icons.security_outlined,
                              title: 'Sin escaneos profundos',
                              detail:
                                  'Los escaneos de seguridad que se ejecuten en tus repositorios aparecerán aquí.',
                            )
                          else if (visible!.isEmpty)
                            EmptyState(
                              icon: Icons.filter_alt_off_outlined,
                              title: 'Sin escaneos con estos filtros',
                              detail:
                                  'Prueba con otro estado o limpia la búsqueda.',
                              actionLabel: 'Limpiar filtros',
                              onAction: () {
                                _searchController.clear();
                                setState(() => _status = null);
                              },
                            )
                          else ...visible.map(
                            (scan) => Padding(
                              padding: const EdgeInsets.only(bottom: 7),
                              child: _ScanCard(scan: scan),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ScanSummaryGrid extends StatelessWidget {
  const _ScanSummaryGrid({required this.scans});

  final List<SecurityScan> scans;

  @override
  Widget build(BuildContext context) {
    final running = scans
        .where((s) => (s.status == 'running' || s.status == 'queued'))
        .length;
    final completed = scans.where((s) => s.status == 'completed').length;
    final failed = scans.where((s) => s.status == 'failed').length;
    final openFindings = scans.fold<int>(
      0,
      (sum, s) => sum + (s.findingsStillOpen ?? 0),
    );
    final spend = scans.fold<double>(0, (sum, s) => sum + (s.spendUsd ?? 0));

    return ResponsiveGrid(
      minItemWidth: 125,
      maxColumns: 5,
      children: [
        StatCard(
          icon: Icons.shield_outlined,
          label: 'Escaneos',
          value: '${scans.length}',
          detail: '$completed completados',
        ),
        StatCard(
          icon: Icons.autorenew,
          label: 'En curso',
          value: '$running',
          accent: KodusColors.info,
        ),
        StatCard(
          icon: Icons.error_outline,
          label: 'Fallidos',
          value: '$failed',
          accent: KodusColors.red,
        ),
        StatCard(
          icon: Icons.report_outlined,
          label: 'Hallazgos abiertos',
          value: '$openFindings',
          accent: KodusColors.orange,
        ),
        StatCard(
          icon: Icons.payments_outlined,
          label: 'Gasto',
          value: formatUsd(spend),
          accent: KodusColors.green,
        ),
      ],
    );
  }
}

class _ScanCard extends StatelessWidget {
  const _ScanCard({required this.scan});

  final SecurityScan scan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = scan.status.toLowerCase();
    final color = KodusColors.status(status);
    final progress = scan.progressFraction;

    return ExpandablePanel(
      leading: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Icon(Icons.shield_outlined, size: 16, color: color),
      ),
      title: Text(
        scan.repository,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: KodusColors.text,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusBadge(label: scan.statusLabel, color: color, dense: true),
                if (scan.mode != null && scan.mode!.isNotEmpty)
                  MetaChip(
                    icon: Icons.route_outlined,
                    label: scan.mode == 'incremental' ? 'Incremental' : 'Completo',
                  ),
                if (scan.modelName != null && scan.modelName!.isNotEmpty)
                  MetaChip(
                    icon: Icons.smart_toy_outlined,
                    label: scan.modelName!,
                  ),
                if (scan.createdAt != null)
                  MetaChip(
                    icon: Icons.schedule_outlined,
                    label: relativeTime(scan.createdAt),
                  ),
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ThinProgress(
                      value: progress,
                      color: color,
                      height: 5,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${scan.unitsDone}/${scan.unitsTotal} unidades',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: KodusColors.textDim,
                      fontFeatures: kTabularFigures,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      children: [
        if (scan.findingsCreated != null || scan.findingsStillOpen != null)
          KeyValueRow(
            label: 'Hallazgos',
            value: [
              if (scan.findingsCreated != null)
                '${scan.findingsCreated} creados',
              if (scan.findingsStillOpen != null)
                '${scan.findingsStillOpen} abiertos',
            ].join(' · '),
            icon: Icons.report_outlined,
          ),
        if (scan.spendUsd != null)
          KeyValueRow(
            label: 'Gasto',
            value: formatUsd(scan.spendUsd!),
            icon: Icons.payments_outlined,
          ),
        if (scan.mode != null)
          KeyValueRow(
            label: 'Modo',
            value: scan.mode == 'incremental' ? 'Incremental' : 'Completo',
            icon: Icons.route_outlined,
          ),
        if (scan.modelName != null && scan.modelName!.isNotEmpty)
          KeyValueRow(
            label: 'Modelo',
            value: scan.modelName!,
            icon: Icons.smart_toy_outlined,
          ),
        if (scan.unitsTotal > 0)
          KeyValueRow(
            label: 'Progreso',
            value: '${scan.unitsDone} / ${scan.unitsTotal} unidades',
            icon: Icons.stacked_bar_chart,
          ),
        if (scan.startedAt != null)
          KeyValueRow(
            label: 'Inicio',
            value: formatDateTime(scan.startedAt),
            icon: Icons.play_arrow_outlined,
          ),
        if (scan.finishedAt != null)
          KeyValueRow(
            label: 'Fin',
            value: formatDateTime(scan.finishedAt),
            icon: Icons.stop_circle_outlined,
          ),
        if (scan.createdAt != null)
          KeyValueRow(
            label: 'Creado',
            value: formatDateTime(scan.createdAt),
            icon: Icons.schedule_outlined,
          ),
        if (scan.error != null && scan.error!.isNotEmpty) ...[
          const SizedBox(height: 8),
          CodeBlock(label: 'Error', code: scan.error!, color: KodusColors.red),
        ],
        if (scan.id != 'unknown') ...[
          const SizedBox(height: 8),
          Text(
            'ID · ${scan.id}',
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
