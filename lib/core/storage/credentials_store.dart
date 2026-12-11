import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/jwt.dart';

/// Almacén seguro de credenciales de la instancia Kodus.
///
/// En Android usa Keystore (EncryptedSharedPreferences/Keystore) y en iOS
/// Keychain, a través de `flutter_secure_storage`.
class CredentialsStore {
  CredentialsStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _kBaseUrl = 'kodus.baseUrl';
  static const _kToken = 'kodus.token';
  static const _kOrganizationId = 'kodus.organizationId';

  /// Guarda la configuración de la instancia. El organizationId se extrae
  /// del JWT (fallback manual si el payload no lo trae).
  Future<void> save({
    required String baseUrl,
    required String token,
    String? organizationId,
  }) async {
    await _storage.write(key: _kBaseUrl, value: baseUrl);
    await _storage.write(key: _kToken, value: token);
    await _storage.write(
      key: _kOrganizationId,
      value: organizationId ?? extractOrganizationId(token) ?? '',
    );
  }

  Future<String?> readBaseUrl() => _storage.read(key: _kBaseUrl);

  Future<String?> readToken() => _storage.read(key: _kToken);

  /// Id de organización decodificado del JWT (para cockpit/usage).
  Future<String?> readOrganizationId() async {
    final stored = await _storage.read(key: _kOrganizationId);
    if (stored != null && stored.isNotEmpty) return stored;
    // Fallback: intenta extraerlo del token actual.
    final token = await readToken();
    if (token == null) return null;
    final extracted = extractOrganizationId(token);
    if (extracted != null) {
      await _storage.write(key: _kOrganizationId, value: extracted);
    }
    return extracted;
  }

  /// Borra las credenciales (cierre de sesión).
  Future<void> clear() async {
    await _storage.delete(key: _kBaseUrl);
    await _storage.delete(key: _kToken);
    await _storage.delete(key: _kOrganizationId);
  }
}
