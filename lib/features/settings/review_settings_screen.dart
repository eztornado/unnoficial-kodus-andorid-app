import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/review_settings.dart';
import '../../core/storage/session_controller.dart';

/// Configuración de review a nivel organización (lectura):
/// `find-by-key?key=review_mode_config` → modo y umbral.
class ReviewSettingsScreen extends ConsumerStatefulWidget {
  const ReviewSettingsScreen({super.key});

  @override
  ConsumerState<ReviewSettingsScreen> createState() =>
      _ReviewSettingsScreenState();
}

class _ReviewSettingsScreenState
    extends ConsumerState<ReviewSettingsScreen> {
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

  String _modeLabel(String? mode) => switch (mode) {
    'comment' => 'Comentarios en el PR',
    'assist' => 'Asistente (sugerencias sin publicar)',
    'automation' => 'Automatización completa',
    _ => mode ?? '—',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Configuración de review')),
      body: FutureBuilder<ReviewSettings?>(
        future: _settings,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Icon(
                  Icons.cloud_off_outlined,
                  size: 56,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 16),
                Text(
                  'No se pudo cargar la configuración',
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Center(
                  child: FilledButton.icon(
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reintentar'),
                  ),
                ),
              ],
            );
          }
          final settings = snapshot.data;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (settings == null || settings.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.tune,
                          size: 48,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Sin configuración personalizada',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'La organización usa los valores por defecto de '
                          'Kodus. La configuración por equipo se edita desde '
                          'el panel web.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              else
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.mode_comment_outlined),
                        title: const Text('Modo de review'),
                        subtitle: Text(_modeLabel(settings.mode)),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.filter_alt_outlined),
                        title: const Text('Umbral mínimo'),
                        subtitle: Text(
                          settings.threshold == null
                              ? 'Por defecto'
                              : settings.threshold!.toUpperCase(),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              Text(
                'La edición de la configuración de review se realiza desde el '
                'panel web; esta vista es de solo lectura.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
