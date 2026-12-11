import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/security_scan.dart';
import '../../core/storage/session_controller.dart';

/// Escaneos profundos (Deep Scan) de seguridad, en modo lectura.
class DeepScanScreen extends ConsumerStatefulWidget {
  const DeepScanScreen({super.key});

  @override
  ConsumerState<DeepScanScreen> createState() => _DeepScanScreenState();
}

class _DeepScanScreenState extends ConsumerState<DeepScanScreen> {
  late Future<List<SecurityScan>?> _scans;

  @override
  void initState() {
    super.initState();
    _scans = _load();
    // Recarga reactiva: si la sesión se restaura tarde (restore/signIn),
    // el cambio del cliente dispara la carga sin pull-to-refresh
    // (propuesta de Kody, PR #13). listenManual se cierra al desmontar.
    ref.listenManual(apiClientProvider, (previous, next) {
      if (!identical(previous, next)) _reload();
    });
  }

  Future<List<SecurityScan>?> _load() {
    final api = ref.read(apiClientProvider);
    if (api == null) return Future.value(null);
    return api.fetchSecurityScans();
  }

  void _reload() {
    setState(() => _scans = _load());
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async => _reload(),
      child: FutureBuilder<List<SecurityScan>?>(
        future: _scans,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _ScanMessage(
              icon: Icons.cloud_off_outlined,
              message: 'No se pudieron cargar los escaneos',
              detail: snapshot.error.toString(),
              onRetry: _reload,
            );
          }
          final scans = snapshot.data;
          if (scans == null) {
            // Sin sesión al montar. Ofrece reintento por si la sesión se
            // restaura más tarde (review Kody, PR #13).
            return _ScanMessage(
              icon: Icons.lock_outline,
              message: 'Sin sesión configurada',
              detail: 'Cuando la app esté conectada a la instancia, '
                  'pulsa Reintentar.',
              onRetry: _reload,
            );
          }
          if (scans.isEmpty) {
            return _ScanMessage(
              icon: Icons.security_outlined,
              message: 'Sin escaneos profundos',
              detail: 'Los escaneos de seguridad que se ejecuten en tus '
                  'repositorios aparecerán aquí.',
            );
          }
          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: scans.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) => _ScanTile(scan: scans[i]),
          );
        },
      ),
    );
  }
}

class _ScanTile extends StatelessWidget {
  const _ScanTile({required this.scan});

  final SecurityScan scan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor = switch (scan.status.toLowerCase()) {
      'completed' => Colors.green,
      'running' || 'queued' => theme.colorScheme.primary,
      'failed' => Colors.red,
      'stopped_by_budget' || 'cancelled' => Colors.orange,
      _ => theme.colorScheme.onSurfaceVariant,
    };

    return ExpansionTile(
      shape: const Border(),
      leading: Icon(Icons.shield_outlined, color: statusColor),
      title: Text(
        scan.repository,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium,
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              scan.statusLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: statusColor,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (scan.progressFraction != null) ...[
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: scan.progressFraction,
                minHeight: 4,
                borderRadius: BorderRadius.circular(2),
              ),
              const SizedBox(height: 4),
              Text(
                '${scan.unitsDone}/${scan.unitsTotal} unidades',
                style: theme.textTheme.labelSmall,
              ),
            ],
          ],
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (scan.findingsCreated != null)
                _MetaRow(
                  icon: Icons.report_outlined,
                  text:
                      'Hallazgos: ${scan.findingsCreated} nuevos'
                      '${scan.findingsStillOpen != null ? ', ${scan.findingsStillOpen} abiertos' : ''}',
                ),
              if (scan.spendUsd != null)
                _MetaRow(icon: Icons.payments_outlined, text: 'Gasto: \$${scan.spendUsd!.toStringAsFixed(2)}'),
              if (scan.mode != null)
                _MetaRow(
                  icon: Icons.route_outlined,
                  text: 'Modo: ${scan.mode == 'incremental' ? 'incremental' : 'completo'}',
                ),
              if (scan.modelName != null)
                _MetaRow(icon: Icons.smart_toy_outlined, text: scan.modelName!),
              if (scan.error != null && scan.error!.isNotEmpty)
                _MetaRow(icon: Icons.error_outline, text: scan.error!),
              if (scan.finishedAt != null)
                _MetaRow(
                  icon: Icons.schedule_outlined,
                  text: 'Terminó: ${scan.finishedAt!.toLocal()}',
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 16, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanMessage extends StatelessWidget {
  const _ScanMessage({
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
