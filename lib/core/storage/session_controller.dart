import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/kodus_api_client.dart';
import 'credentials_store.dart';

/// Proveedor del almacén seguro de credenciales.
final credentialsStoreProvider =
    Provider<CredentialsStore>((ref) => CredentialsStore());

/// Estado de la sesión contra la instancia Kodus.
class SessionState {
  const SessionState({
    this.baseUrl,
    this.token,
    this.organizationId,
    this.initialized = false,
  });

  /// URL base de la instancia self-hosted (o Kodus Cloud), ej.
  /// `https://kodus.midominio.com`.
  final String? baseUrl;
  final String? token;

  /// Id de organización decodificado del JWT (cockpit/usage).
  final String? organizationId;

  /// `true` cuando ya se intentó restaurar la sesión guardada al arrancar.
  final bool initialized;

  bool get isAuthenticated => baseUrl != null && token != null;

  SessionState copyWith({
    String? baseUrl,
    String? token,
    String? organizationId,
    bool? initialized,
  }) {
    return SessionState(
      baseUrl: baseUrl ?? this.baseUrl,
      token: token ?? this.token,
      organizationId: organizationId ?? this.organizationId,
      initialized: initialized ?? this.initialized,
    );
  }
}

/// Controlador de la sesión: restaura, guarda y borra credenciales.
class SessionController extends StateNotifier<SessionState> {
  SessionController(this._store) : super(const SessionState());

  final CredentialsStore _store;

  /// Restaura la sesión persistida (se llama en el arranque).
  Future<void> restore() async {
    final baseUrl = await _store.readBaseUrl();
    final token = await _store.readToken();
    final organizationId = await _store.readOrganizationId();
    state = SessionState(
      baseUrl: baseUrl,
      token: token,
      organizationId: organizationId,
      initialized: true,
    );
  }

  /// Guarda la configuración de la instancia y marca la sesión como activa.
  Future<void> signIn({required String baseUrl, required String token}) async {
    await _store.save(baseUrl: baseUrl, token: token);
    final organizationId = await _store.readOrganizationId();
    state = state.copyWith(
      baseUrl: baseUrl,
      token: token,
      organizationId: organizationId,
      initialized: true,
    );
  }

  /// Cierra la sesión y borra las credenciales del almacén seguro.
  Future<void> signOut() async {
    await _store.clear();
    state = SessionState(
      baseUrl: null,
      token: null,
      organizationId: null,
      initialized: true,
    );
  }
}

final sessionProvider = StateNotifierProvider<SessionController, SessionState>(
  (ref) => SessionController(ref.watch(credentialsStoreProvider)),
);

/// Cliente API asociado a la sesión activa (`null` si no hay sesión).
final apiClientProvider = Provider<KodusApiClient?>((ref) {
  final session = ref.watch(sessionProvider);
  final baseUrl = session.baseUrl;
  final token = session.token;
  if (baseUrl == null || token == null) return null;
  return KodusApiClient(baseUrl: baseUrl, token: token);
});
