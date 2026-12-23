import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/byok.dart';
import '../../core/storage/session_controller.dart';
import '../../ui/kodus_colors.dart';
import '../../ui/widgets/common.dart';

/// AI providers (BYOK): configuración actual de proveedores LLM de la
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
    // fetchByokConfig devuelve null si no hay config (404 gestionado en el
    // cliente); los errores de red propagan a la rama de reintento.
    final config = await api.fetchByokConfig();
    final providers = await api.fetchByokProviders();
    return (config, providers);
  }

  void _reload() {
    setState(() {
      _testResult = null;
      _data = _load();
    });
  }

  Future<void> _refresh() async {
    _reload();
    await _data.catchError((_) => null);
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
    return RefreshIndicator(
      color: KodusColors.accent,
      backgroundColor: KodusColors.cardLv2,
      onRefresh: _refresh,
      child: FutureBuilder<(ByokConfig?, List<ByokProvider>)?>(
        future: _data,
        builder: (context, snapshot) {
          final hasData = snapshot.hasData && snapshot.data != null;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              ContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ScreenHeader(
                      eyebrow: 'Organización',
                      title: 'AI providers',
                      subtitle:
                          'Configuración BYOK de la organización y prueba de conexión de claves de proveedores LLM.',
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
                              !hasData)
                            const LoadingPanel(rows: 4)
                          else if (snapshot.hasError && !hasData)
                            ErrorPanel(
                              message: 'No se pudo cargar la configuración BYOK',
                              detail: snapshot.error.toString(),
                              onRetry: _reload,
                            )
                          else if (!hasData)
                            const EmptyState(
                              icon: Icons.lock_outline,
                              title: 'Sin sesión configurada',
                              detail:
                                  'Conecta tu instancia para consultar los proveedores LLM.',
                            )
                          else ..._content(snapshot.data!),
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

  List<Widget> _content((ByokConfig?, List<ByokProvider>) data) {
    final (config, providers) = data;
    return [
      _ConfigCard(config: config),
      const SizedBox(height: 18),
      const SectionHeader(
        'Probar una clave',
        subtitle: 'Se envía a tu instancia para validar la conexión',
      ),
      KPanel(
        padding: const EdgeInsets.all(14),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<ByokProvider>(
                initialValue: _selectedProvider,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Proveedor',
                  prefixIcon: Icon(Icons.smart_toy_outlined),
                ),
                items: [
                  for (final p in providers)
                    DropdownMenuItem(value: p, child: Text(p.name)),
                ],
                onChanged: (p) => setState(() => _selectedProvider = p),
                validator: (p) => p == null ? 'Selecciona un proveedor' : null,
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
                validator: (v) => (v?.trim().isEmpty ?? true)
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
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: _testing ? null : _testConnection,
                  icon: _testing
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bolt_outlined, size: 17),
                  label: const Text('Probar conexión'),
                ),
              ),
              if (_testResult != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (_testResult!.ok
                            ? KodusColors.green
                            : KodusColors.red)
                        .withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: (_testResult!.ok
                              ? KodusColors.green
                              : KodusColors.red)
                          .withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _testResult!.ok
                            ? Icons.check_circle_outline
                            : Icons.error_outline,
                        size: 17,
                        color: _testResult!.ok
                            ? KodusColors.green
                            : KodusColors.red,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _testResult!.message ??
                              (_testResult!.ok ? 'Conexión correcta' : 'Falló'),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: _testResult!.ok
                                    ? KodusColors.green
                                    : KodusColors.red,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.shield_outlined,
              size: 14,
              color: KodusColors.textDim,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              'La clave solo se envía a tu instancia para la prueba y no se guarda en la app. '
              'Para configurar el BYOK definitivo usa el panel web.',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: KodusColors.textDim,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    ];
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
      return KPanel(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: KodusColors.cardLv2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: KodusColors.border),
              ),
              child: const Icon(
                Icons.extension_outlined,
                size: 16,
                color: KodusColors.textDim,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sin BYOK configurado',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: KodusColors.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'La organización usa la configuración de LLM por defecto.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: KodusColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return KPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            'Configuración actual',
            trailing: Wrap(
              spacing: 5,
              children: [
                CountBadge(
                  icon: Icons.vpn_key_outlined,
                  count: cfg.credentials.length,
                  color: KodusColors.accent,
                  tooltip: 'Credenciales',
                ),
                CountBadge(
                  icon: Icons.smart_toy_outlined,
                  count: cfg.models.length,
                  color: KodusColors.secondary,
                  tooltip: 'Modelos',
                ),
              ],
            ),
          ),
          if (cfg.credentials.isEmpty)
            Text(
              'Sin credenciales propias (usando claves gestionadas).',
              style: theme.textTheme.bodySmall?.copyWith(
                color: KodusColors.textSecondary,
              ),
            )
          else
            for (var i = 0; i < cfg.credentials.length; i++) ...[
              if (i > 0) const Divider(height: 14, color: KodusColors.border),
              _CredentialRow(credential: cfg.credentials[i]),
            ],
          if (cfg.models.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(height: 1, color: KodusColors.border),
            const SizedBox(height: 10),
            Text(
              'MODELOS CONFIGURADOS',
              style: theme.textTheme.labelSmall?.copyWith(
                color: KodusColors.textDim,
                letterSpacing: 1.0,
                fontWeight: FontWeight.w700,
                fontSize: 9.5,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final m in cfg.models)
                  MetaChip(
                    icon: Icons.model_training_outlined,
                    label: m.model,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CredentialRow extends StatelessWidget {
  const _CredentialRow({required this.credential});

  final ByokCredential credential;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          credential.managed ? Icons.business_outlined : Icons.vpn_key_outlined,
          size: 16,
          color: credential.managed ? KodusColors.info : KodusColors.accent,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                credential.provider,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: KodusColors.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                credential.managed
                    ? 'Gestionado por Kodus'
                    : 'Clave propia (cifrada)',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: KodusColors.textDim,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
