/// Modelos para la sección BYOK (Bring Your Own Key) de Kodus.
///
/// Shapes reales de `libs/llm/byok-config.ts` y de la respuesta de
/// `GET /organization-parameters/list-providers` en kodustech/kodus-ai.
/// Parseo tolerante.
library;

/// Proveedor de LLM soportado por la instancia.
class ByokProvider {
  const ByokProvider({
    required this.id,
    required this.name,
    this.requiresApiKey = true,
    this.requiresBaseUrl = false,
    this.acceptsBaseUrl = false,
    this.doc,
  });

  final String id;
  final String name;
  final bool requiresApiKey;
  final bool requiresBaseUrl;
  final bool acceptsBaseUrl;
  final String? doc;

  factory ByokProvider.fromJson(Map<String, dynamic> json) {
    bool boolOf(Object? v) => v is bool ? v : v?.toString() == 'true';
    return ByokProvider(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? json['id']?.toString() ?? '',
      requiresApiKey: boolOf(json['requiresApiKey']),
      requiresBaseUrl: boolOf(json['requiresBaseUrl']),
      acceptsBaseUrl: boolOf(json['acceptsBaseUrl']),
      doc: json['doc']?.toString(),
    );
  }
}

/// Credencial BYOK configurada (clave cifrada; nunca se muestra).
class ByokCredential {
  const ByokCredential({
    required this.id,
    required this.provider,
    this.managed = false,
  });

  final String id;
  final String provider;
  final bool managed;

  factory ByokCredential.fromJson(Map<String, dynamic> json) {
    return ByokCredential(
      id: json['id']?.toString() ?? 'unknown',
      provider: json['provider']?.toString() ?? 'desconocido',
      managed: json['managed'] is bool ? json['managed'] as bool : false,
    );
  }
}

/// Modelo configurado que referencia a una credencial.
class ByokModelConfig {
  const ByokModelConfig({
    required this.id,
    required this.credentialId,
    required this.model,
  });

  final String id;
  final String credentialId;
  final String model;

  factory ByokModelConfig.fromJson(Map<String, dynamic> json) {
    return ByokModelConfig(
      id: json['id']?.toString() ?? 'unknown',
      credentialId: json['credentialId']?.toString() ?? '',
      model: json['model']?.toString() ?? 'desconocido',
    );
  }
}

/// Config BYOK de la organización (`find-by-key?key=byok_config`).
class ByokConfig {
  const ByokConfig({this.credentials = const [], this.models = const []});

  final List<ByokCredential> credentials;
  final List<ByokModelConfig> models;

  bool get isEmpty => credentials.isEmpty && models.isEmpty;

  factory ByokConfig.fromJson(Map<String, dynamic> json) {
    List<T> listOf<T>(
      Object? raw,
      T Function(Map<String, dynamic>) fromJson,
    ) => (raw as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(fromJson)
        .toList();

    return ByokConfig(
      credentials: listOf(json['credentials'], ByokCredential.fromJson),
      models: listOf(json['models'], ByokModelConfig.fromJson),
    );
  }
}

/// Resultado de `POST /test-byok`.
class ByokTestResult {
  const ByokTestResult({required this.ok, this.message});

  final bool ok;
  final String? message;

  factory ByokTestResult.fromJson(Map<String, dynamic> json) {
    final ok =
        json['success'] is bool
            ? json['success'] as bool
            : json['ok'] is bool
            ? json['ok'] as bool
            : json['valid'] == true;
    return ByokTestResult(
      ok: ok,
      message: json['message']?.toString(),
    );
  }
}
