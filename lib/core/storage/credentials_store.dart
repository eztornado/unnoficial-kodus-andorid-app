import 'package:flutter_secure_storage/flutter_secure_storage.dart';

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

  /// Guarda la configuración de la instancia.
  Future<void> save({required String baseUrl, required String token}) async {
    await _storage.write(key: _kBaseUrl, value: baseUrl);
    await _storage.write(key: _kToken, value: token);
  }

  Future<String?> readBaseUrl() => _storage.read(key: _kBaseUrl);

  Future<String?> readToken() => _storage.read(key: _kToken);

  /// Borra las credenciales (cierre de sesión).
  Future<void> clear() async {
    await _storage.delete(key: _kBaseUrl);
    await _storage.delete(key: _kToken);
  }
}
