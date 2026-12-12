import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/kodus_api_client.dart';
import '../../core/storage/session_controller.dart';

/// Pantalla inicial de configuración: URL de la instancia self-hosted y
/// token de acceso de la API.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _urlController = TextEditingController();
  final _tokenController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _connecting = false;
  bool _loginWithEmail = false;

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _connecting = true);
    final messenger = ScaffoldMessenger.of(context);
    final baseUrl = KodusApiClient.normalizeBaseUrl(_urlController.text);

    try {
      // En instancias self-hosted el flujo natural es POST /auth/login con
      // email y contraseña (el JWT resultante es lo que el API espera como
      // Bearer); el token manual queda como alternativa para quien ya lo
      // tenga (depuración kodus-api.reigreengroup.com).
      String token;
      if (_loginWithEmail) {
        // El login prueba las mismas bases candidatas que probeApiBase: si
        // el API vive en la raíz y el usuario añadió /api de más, un único
        // intento contra la baseUrl fallaría con credenciales válidas
        // (review Kody, PR #21).
        String? emailToken;
        for (final base in KodusApiClient.apiCandidateBases(baseUrl)) {
          emailToken = await KodusApiClient(baseUrl: base).login(
            email: _emailController.text.trim(),
            password: _passwordController.text,
          );
          if (emailToken != null && emailToken.isNotEmpty) break;
        }
        token = emailToken ?? '';
        if (token.isEmpty) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                'Credenciales incorrectas para esta instancia',
              ),
            ),
          );
          return;
        }
      } else {
        token = _tokenController.text.trim();
      }

      // Detecta dónde vive la API (raíz o /api) ANTES de exigir nada a la
      // raíz: en instancias sin web en la raíz el ping daría 404 y bloquearía
      // el probe de /api (review Kody, PR #18). El ping solo aporta contexto
      // de error si el probe falla.
      final client = KodusApiClient(baseUrl: baseUrl, token: token);
      final pingStatus = await client.ping().catchError((Object _) => 0);
      final probe = await KodusApiClient.probeApiBase(
        baseUrl: baseUrl,
        token: token,
      );
      final apiBase = probe.apiBase;
      if (apiBase == null) {
        // El probe falló: traduce el diagnóstico a un mensaje accionable.
        if (probe.redirectedToWebLogin) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                'Tu instancia redirige el API al login del panel web '
                '(Auth.js), así que la app nunca puede autenticarse con su '
                'token. En Kodus self-hosted el API (NestJS) corre aparte '
                'del web: expónlo en tu proxy (ej. https://dominio/api → '
                'api:3001) sin la sesión del panel y reintenta.',
              ),
            ),
          );
          return;
        }
        if (pingStatus == 401 || pingStatus == 403) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('El token de API no es válido para esta instancia'),
            ),
          );
        } else if (pingStatus >= 200 && pingStatus < 300) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                'No se encontró la API en $baseUrl ni $baseUrl/api. '
                'Revisa la URL de la API de tu instancia.',
              ),
            ),
          );
        } else {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                pingStatus == 0
                    ? 'No se pudo conectar. Revisa la URL y tu conexión.'
                    : 'La instancia respondió con error $pingStatus',
              ),
            ),
          );
        }
        return;
      }
      await ref.read(sessionProvider.notifier).signIn(
            baseUrl: baseUrl,
            token: token,
            apiBaseUrl: apiBase,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('API detectada en $apiBase')),
        );
        context.go('/');
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo conectar. Revisa la URL, el token y tu conexión.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.merge_rounded,
                    size: 64,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Conecta tu Kodus',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'App no oficial para instancias self-hosted de Kodus.\n'
                    'Introduce la URL de tu instancia y autentícate con '
                    'email y contraseña, o con un token de API.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
                  TextFormField(
                    controller: _urlController,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.url],
                    decoration: const InputDecoration(
                      labelText: 'URL de la instancia',
                      hintText: 'https://kodus.midominio.com',
                      prefixIcon: Icon(Icons.dns_outlined),
                    ),
                    validator: (value) {
                      final v = value?.trim() ?? '';
                      if (v.isEmpty) {
                        return 'Introduce la URL de tu instancia';
                      }
                      try {
                        final normalized = KodusApiClient.normalizeBaseUrl(v);
                        final host = Uri.parse(normalized).host;
                        if (!host.contains('.')) {
                          return 'Introduce una URL válida (incluye https://)';
                        }
                      } on ArgumentError {
                        return 'Usa https:// (http solo para localhost o red local)';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  // Alternativa de autenticación: email+contraseña (POST
                  // /auth/login, el flujo natural del API self-hosted) o
                  // token manual (depuración self-hosted).
                  Align(
                    alignment: Alignment.center,
                    child: TextButton.icon(
                      onPressed: _connecting
                          ? null
                          : () =>
                              setState(() => _loginWithEmail = !_loginWithEmail),
                      icon: Icon(
                        _loginWithEmail
                            ? Icons.key_outlined
                            : Icons.alternate_email,
                      ),
                      label: Text(
                        _loginWithEmail
                            ? 'Usar token de API'
                            : 'Iniciar sesión con email y contraseña',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_loginWithEmail) ...[
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        hintText: 'tu@correo.com',
                        prefixIcon: Icon(Icons.alternate_email),
                      ),
                      validator: (value) {
                        final v = value?.trim() ?? '';
                        return v.isEmpty ? 'Introduce tu email' : null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: true,
                      autocorrect: false,
                      // Seguridad (review Kody, PR #2): sin sugerencias ni
                      // autocompletado para que el teclado no memorice.
                      enableSuggestions: false,
                      keyboardType: TextInputType.visiblePassword,
                      decoration: const InputDecoration(
                        labelText: 'Contraseña',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                      validator: (value) =>
                          (value?.isEmpty ?? true) ? 'Introduce tu contraseña' : null,
                    ),
                  ] else ...[
                    TextFormField(
                      controller: _tokenController,
                      obscureText: true,
                      autocorrect: false,
                      // Seguridad (review Kody, PR #2): sin sugerencias ni
                      // autocompletado para que el teclado no memorice el token.
                      enableSuggestions: false,
                      keyboardType: TextInputType.visiblePassword,
                      decoration: const InputDecoration(
                        labelText: 'Token de API',
                        hintText: '••••••••••••••••',
                        prefixIcon: Icon(Icons.key_outlined),
                      ),
                      validator: (value) =>
                          (value?.trim().isEmpty ?? true)
                              ? 'Introduce tu token de API'
                              : null,
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _connecting ? null : _connect,
                    child: _connecting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Conectar'),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'El token se guarda cifrado en el dispositivo '
                    '(Keystore / Keychain).',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
