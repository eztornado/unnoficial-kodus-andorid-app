import 'dart:convert';

/// Utilidades para decodificar el payload de un JWT sin verificar firma
/// (solo lectura en cliente, igual que hace el panel web para obtener el
/// organizationId de la sesión).
Map<String, dynamic>? decodeJwtPayload(String token) {
  final parts = token.split('.');
  if (parts.length != 3) return null;
  try {
    final normalized = base64Url.normalize(parts[1].replaceAll('=', ''));
    final decoded = utf8.decode(base64Url.decode(normalized));
    final json = jsonDecode(decoded);
    return json is Map<String, dynamic> ? json : null;
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}

/// Extrae el id de organización del payload del JWT de Kodus.
///
/// El payload contiene el usuario con su organización; se busca de forma
/// tolerante `organization.uuid` / `organizationId`.
String? extractOrganizationId(String token) {
  final payload = decodeJwtPayload(token);
  if (payload == null) return null;
  final org = payload['organization'];
  if (org is Map<String, dynamic>) {
    final uuid = org['uuid'] ?? org['id'];
    if (uuid != null && uuid.toString().isNotEmpty) return uuid.toString();
  }
  final flat = payload['organizationId'];
  if (flat != null && flat.toString().isNotEmpty) return flat.toString();
  final user = payload['user'];
  if (user is Map<String, dynamic>) {
    final org2 = user['organization'];
    if (org2 is Map<String, dynamic>) {
      final uuid = org2['uuid'] ?? org2['id'];
      if (uuid != null && uuid.toString().isNotEmpty) return uuid.toString();
    }
  }
  return null;
}
