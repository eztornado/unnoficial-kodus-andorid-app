import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/byok.dart';
import '../../core/storage/session_controller.dart';

/// Pantalla BYOK: configuración actual de proveedores LLM de la
/// organización y prueba de conexión de claves (`POST /test-byok`).
class ByokScreen extends ConsumerStatefulWidget {
  const ByokScreen({super.key});

  @override
  ConsumerState<ByokScreen> createState() => _ByokScreenState();
}

class _ByokScreenState extends ConsumerState<ByokScreen> {
  late Future<(ByokConfig?, List<ByokProvider>)?> _data;
  final _formKey = GlobalKey<FormState>();
  final _apiKeyController = TextEditingController();
  final _baseUrlController = TextEditingController();
  ByokProvider? _selectedProvider;
  bool _testing = false;
  ByokTestResult? _testResult;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _baseUrlController.dispose();
    super.dispose();
  }

  Future<(ByokConfig?, List<ByokProvider>)?> _load() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return null;
    // Un 404 del config es el caso legítimo "sin BYOK configurado"; otros
    // errores de red se propagan para que la UI ofrezca reintento
    // (review Kody, PR #9).
    final config = await api.fetchByokConfig().catchError((Object e) {
      if (e is DioException && e.response?.statusCode == 404) return null;
      throw e;
    });
    final providers = await api.fetchByokProviders();
    return (config, providers);
  }

  void _reload() {
    setState(() {
      _testResult = null;
      _data = _load();
    });
  }

  Future<void> _testConnection() async {
    if (!_formKey.currentState!.validate()) return;
    final provider = _selectedProvider;
    if (provider == null) return;

    final api = ref.read(apiClientProvider);
    if (api == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Sin sesión configurada')));
      return;
    }

    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      final result = await api.testByok(
        provider: provider.id,
        apiKey: _apiKeyController.text.trim(),
        baseURL: provider.acceptsBaseUrl ? _baseUrlController.text.trim() : null,
      );
      if (!mounted) return;
      setState(() => _testResult = result);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.ok
                ? 'Conexión OK${result.message != null ? ': ${result.message}' : ''}'
                : 'La prueba falló${result.message != null ? ': ${result.message}' : ''}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _testResult = ByokTestResult(ok: false, message: '$e'));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al probar la conexión: $e')),
      );
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Proveedores LLM (BYOK)')),
      body: FutureBuilder<(ByokConfig?, List<ByokProvider>)?>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          // El chequeo de error DEBE preceder al destructuring de data:
          // con error, data es null y desestructurar lanzaría antes de
          // llegar a la rama de reintento (review Kody, PR #9).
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
                  'No se pudo cargar la configuración BYOK',
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  snapshot.error.toString(),
                  style: theme.textTheme.bodySmall,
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
          final data = snapshot.data;
          if (data == null) {
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 56,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 16),
                Text(
                  'Sin sesión configurada',
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
              ],
            );
          }
          final (config, providers) = data;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _ConfigCard(config: config),
              const SizedBox(height: 24),
              Text(
                'Probar una clave',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<ByokProvider>(
                          initialValue: _selectedProvider,
                          decoration: const InputDecoration(
                            labelText: 'Proveedor',
                            prefixIcon: Icon(Icons.smart_toy_outlined),
                          ),
                          items: [
                            for (final p in providers)
                              DropdownMenuItem(value: p, child: Text(p.name)),
                          ],
                          onChanged: (p) =>
                              setState(() => _selectedProvider = p),
                          validator: (p) =>
                              p == null ? 'Selecciona un proveedor' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _apiKeyController,
                          obscureText: true,
                          autocorrect: false,
                          enableSuggestions: false,
                          keyboardType: TextInputType.visiblePassword,
                          decoration: const InputDecoration(
                            labelText: 'API key',
                            hintText: '••••••••••••••••',
                            prefixIcon: Icon(Icons.key_outlined),
                          ),
                          validator: (v) =>
                              (v?.trim().isEmpty ?? true)
                                  ? 'Introduce la API key'
                                  : null,
                        ),
                        if (_selectedProvider?.acceptsBaseUrl ?? false) ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _baseUrlController,
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            decoration: InputDecoration(
                              labelText:
                                  'Base URL${_selectedProvider?.requiresBaseUrl ?? false ? ' *' : ''}',
                              prefixIcon: const Icon(Icons.link),
                            ),
                            validator: (v) =>
                                (_selectedProvider?.requiresBaseUrl ?? false) &&
                                        (v?.trim().isEmpty ?? true)
                                    ? 'Este proveedor requiere base URL'
                                    : null,
                          ),
                        ],
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _testing ? null : _testConnection,
                          icon: _testing
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.bolt_outlined),
                          label: const Text('Probar conexión'),
                        ),
                        if (_testResult != null) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Icon(
                                _testResult!.ok
                                    ? Icons.check_circle_outline
                                    : Icons.error_outline,
                                size: 20,
                                color: _testResult!.ok
                                    ? Colors.green
                                    : theme.colorScheme.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _testResult!.message ??
                                      (_testResult!.ok ? 'OK' : 'Falló'),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'La clave solo se envía a tu instancia para la prueba; no se '
                'guarda en la app. Para configurar el BYOK definitivo usa el '
                'panel web.',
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

class _ConfigCard extends StatelessWidget {
  const _ConfigCard({required this.config});

  final ByokConfig? config;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cfg = config;

    if (cfg == null || cfg.isEmpty) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.extension_outlined),
          title: const Text('Sin BYOK configurado'),
          subtitle: const Text(
            'La organización usa la configuración de LLM por defecto.',
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Configuración actual',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            if (cfg.credentials.isEmpty)
              Text(
                'Sin credenciales propias (usando claves gestionadas).',
                style: theme.textTheme.bodyMedium,
              )
            else
              for (final c in cfg.credentials)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    c.managed ? Icons.business_outlined : Icons.vpn_key_outlined,
                    size: 20,
                  ),
                  title: Text('Proveedor: ${c.provider}'),
                  subtitle: Text(c.managed ? 'gestionado por Kodus' : 'propia (cifrada)'),
                ),
            if (cfg.models.isNotEmpty) ...[
              const Divider(),
              Text('Modelos configurados', style: theme.textTheme.labelLarge),
              for (final m in cfg.models)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.model_training_outlined, size: 20),
                  title: Text(m.model),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
