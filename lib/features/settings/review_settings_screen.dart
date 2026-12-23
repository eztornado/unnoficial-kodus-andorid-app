import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/review_settings.dart';
import '../../core/storage/session_controller.dart';
import '../../ui/kodus_colors.dart';
import '../../ui/widgets/common.dart';

/// Configuración general de review de la organización (lectura):
/// `find-by-key?key=review_mode_config` → modo y umbral.
class ReviewSettingsScreen extends ConsumerStatefulWidget {
  const ReviewSettingsScreen({super.key});

  @override
  ConsumerState<ReviewSettingsScreen> createState() =>
      _ReviewSettingsScreenState();
}

class _ReviewSettingsScreenState extends ConsumerState<ReviewSettingsScreen> {
  late Future<ReviewSettings?> _settings;

  @override
  void initState() {
    super.initState();
    _settings = _load();
  }

  Future<ReviewSettings?> _load() {
    final api = ref.read(apiClientProvider);
    if (api == null) return Future.value(null);
    return api.fetchReviewSettings();
  }

  void _reload() {
    setState(() => _settings = _load());
  }

  Future<void> _refresh() async {
    _reload();
    await _settings.catchError((_) => null);
  }

  String _modeLabel(String? mode) => switch (mode) {
    'comment' => 'Comentarios en el PR',
    'assist' => 'Asistente (sugerencias sin publicar)',
    'automation' => 'Automatización completa',
    _ => mode ?? 'Por defecto',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return RefreshIndicator(
      color: KodusColors.accent,
      backgroundColor: KodusColors.cardLv2,
      onRefresh: _refresh,
      child: FutureBuilder<ReviewSettings?>(
        future: _settings,
        builder: (context, snapshot) {
          final settings = snapshot.data;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ScreenHeader(
                      eyebrow: 'Code review · General',
                      title: 'Configuración de review',
                      subtitle:
                          'Modo de review y umbral mínimo de severidad configurados para la organización.',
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
                          if (snapshot.connectionState ==
                                  ConnectionState.waiting &&
                              !snapshot.hasData)
                            const LoadingPanel(rows: 3)
                          else if (snapshot.hasError && !snapshot.hasData)
                            ErrorPanel(
                              message: 'No se pudo cargar la configuración',
                              detail: snapshot.error.toString(),
                              onRetry: _reload,
                            )
                          else if (settings == null || settings.isEmpty)
                            KPanel(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: KodusColors.accentSoft,
                                      borderRadius: BorderRadius.circular(9),
                                      border: Border.all(
                                        color: KodusColors.accent.withValues(
                                          alpha: 0.25,
                                        ),
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.tune,
                                      size: 19,
                                      color: KodusColors.accent,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Sin configuración personalizada',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      color: KodusColors.text,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    'La organización usa los valores por defecto de Kodus. '
                                    'La configuración por equipo se edita desde el panel web.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: KodusColors.textSecondary,
                                      height: 1.45,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            _SettingPanel(
                              icon: Icons.mode_comment_outlined,
                              label: 'Modo de review',
                              value: _modeLabel(settings.mode),
                              badge: StatusBadge(
                                label: settings.mode ?? 'default',
                                color: _modeColor(settings.mode),
                              ),
                              description: _modeDescription(settings.mode),
                            ),
                            const SizedBox(height: 10),
                            _SettingPanel(
                              icon: Icons.filter_alt_outlined,
                              label: 'Umbral mínimo',
                              value: settings.threshold == null
                                  ? 'Por defecto'
                                  : settings.threshold!.toUpperCase(),
                              badge: settings.threshold == null
                                  ? const StatusBadge(
                                      label: 'Default',
                                      color: KodusColors.textDim,
                                    )
                                  : SeverityBadge(
                                      severity: settings.threshold!,
                                    ),
                              description:
                                  'Solo los hallazgos con esta severidad o superior se comentan en el PR.',
                            ),
                          ],
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 1),
                                child: Icon(
                                  Icons.info_outline,
                                  size: 14,
                                  color: KodusColors.textDim,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  'La edición de la configuración de review se realiza desde el panel web; esta vista es de solo lectura.',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: KodusColors.textDim,
                                    height: 1.45,
                                  ),
                                ),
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
          );
        },
      ),
    );
  }

  Color _modeColor(String? mode) => switch (mode) {
    'automation' => KodusColors.green,
    'assist' => KodusColors.info,
    'comment' => KodusColors.accent,
    _ => KodusColors.textDim,
  };

  String _modeDescription(String? mode) => switch (mode) {
    'comment' =>
      'Kody publica comentarios y sugerencias directamente en el pull request.',
    'assist' =>
      'Kody genera sugerencias para revisarlas antes de publicarlas en el PR.',
    'automation' =>
      'Kody ejecuta el flujo completo de review y publicación de forma automática.',
    _ => 'Modo por defecto de la instancia para los reviews de Kody.',
  };
}

class _SettingPanel extends StatelessWidget {
  const _SettingPanel({
    required this.icon,
    required this.label,
    required this.value,
    required this.badge,
    required this.description,
  });

  final IconData icon;
  final String label;
  final String value;
  final Widget badge;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return KPanel(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: KodusColors.cardLv2,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: KodusColors.border),
            ),
            child: Icon(icon, size: 17, color: KodusColors.accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label.toUpperCase(),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: KodusColors.textDim,
                          letterSpacing: 1.0,
                          fontWeight: FontWeight.w700,
                          fontSize: 9.5,
                        ),
                      ),
                    ),
                    badge,
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: KodusColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: KodusColors.textSecondary,
                    height: 1.4,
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
