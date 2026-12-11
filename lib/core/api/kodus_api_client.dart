import 'package:dio/dio.dart';

import '../models/cockpit_validation.dart';
import '../models/issue.dart';
import '../models/byok.dart';
import '../models/kody_rule.dart';
import '../models/organization.dart';
import '../models/pull_request.dart';
import '../models/review_settings.dart';
import '../models/security_scan.dart';
import '../models/suggestion.dart';
import '../models/usage_overview.dart';

/// Cliente HTTP para la API de una instancia Kodus (self-hosted o Kodus Cloud).
///
/// IMPORTANTE: [baseUrl] es la **URL de la API**, no la de la interfaz web.
/// En self-hosted detrás de proxy la API suele estar bajo un prefijo
/// (típicamente `/api`) o en otro host/puerto: usa [probeApiBase] para
/// detectar la ruta correcta.
///
/// Endpoints mapeados desde `apps/api` de kodustech/kodus-ai (NestJS):
///  - `POST /auth/login` → sesión de usuario
///  - `GET  /pull-requests/executions` → ejecuciones de review por PR
///
/// TODO(hito-1): afinar parámetros/paginación exactos contra una instancia
/// real y añadir `POST /auth/refresh` para renovar el token.
class KodusApiClient {
  KodusApiClient({required String baseUrl, String? token, Dio? dio})
    : _dio =
        dio ??
        Dio(
          BaseOptions(
            baseUrl: normalizeBaseUrl(baseUrl),
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 30),
            headers: {'Accept': 'application/json'},
            validateStatus: (status) => status != null && status < 500,
          ),
        ) {
    if (token != null) setToken(token);
  }

  final Dio _dio;

  /// Normaliza la URL introducida por el usuario: quita barra final.
  ///
  /// Seguridad (review Kody, PR #2): exige `https://` para no enviar el
  /// token Bearer en claro. Solo se permite `http://` en hosts locales o de
  /// red privada (desarrollo contra un self-hosted en LAN).
  static String normalizeBaseUrl(String url) {
    var normalized = url.trim();
    final hasScheme = RegExp(
      r'^[a-zA-Z][a-zA-Z0-9+.-]*://',
    ).hasMatch(normalized);
    if (hasScheme) {
      final uri = Uri.parse(normalized);
      final isHttps = uri.scheme.toLowerCase() == 'https';
      if (!isHttps && !_isPrivateOrLocal(uri.host)) {
        throw ArgumentError.value(
          url,
          'url',
          'La URL de la instancia debe usar https://',
        );
      }
    } else {
      normalized = 'https://$normalized';
    }
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  /// `true` para localhost o rangos privados (LAN self-hosted).
  ///
  /// Solo acepta **literales IPv4** (localhost es la excepción por nombre):
  /// un hostname como `10.evil.com` empieza por el prefijo de un rango
  /// privado pero es un host público y debe exigir https (review Kody,
  /// PR #3 — evitar filtrar el Bearer token en claro).
  static bool _isPrivateOrLocal(String host) {
    final h = host.toLowerCase();
    if (h == 'localhost') return true;
    final match = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$')
        .firstMatch(h);
    if (match == null) return false; // hostname, no IPv4 literal
    final octets = [1, 2, 3, 4].map((g) => int.parse(match.group(g)!)).toList();
    if (octets.any((o) => o > 255)) return false; // no es IPv4 válida
    final a = octets[0], b = octets[1];
    return a == 10 || // 10.0.0.0/8
        a == 127 || // loopback
        (a == 192 && b == 168) || // 192.168.0.0/16
        (a == 172 && b >= 16 && b <= 31); // 172.16.0.0/12
  }

  void setToken(String token) {
    _dio.options.headers['Authorization'] = 'Bearer $token';
  }

  /// Comprueba que la instancia responde (cualquier HTTP < 500 vale).
  ///
  /// Devuelve el código de estado HTTP observado o lanza [DioException] si no
  /// hay respuesta de red.
  Future<int> ping() async {
    final response = await _dio.get<void>('/');
    return response.statusCode ?? 0;
  }

  /// Detecta la ruta donde vive la API de la instancia.
  ///
  /// Los despliegues self-hosted detrás de proxy suelen servir la interfaz
  /// web en `/` y la API bajo un prefijo (típicamente `/api`) o en otro
  /// host/puerto. Prueba candidatos contra un endpoint autenticado y
  /// devuelve la URL base de la API detectada (`null` si ninguna responde
  /// como API).
  ///
  /// Un 401/403 valida el candidato SOLO si el cuerpo es JSON: un proxy o
  /// WAF protegiendo la web también devuelve 401/403 pero en HTML
  /// (review Kody, PR #18). Los candidatos se prueban en orden (primero
  /// `/api`, el caso proxy más común) y cualquier excepción en uno no
  /// aborta los siguientes.
  static const List<String> _apiCandidatePaths = ['/api', ''];

  static Future<String?> probeApiBase({
    required String baseUrl,
    required String token,
  }) async {
    final normalized = normalizeBaseUrl(baseUrl);
    for (final path in _apiCandidatePaths) {
      final candidate = '$normalized$path';
      final client = KodusApiClient(baseUrl: candidate, token: token);
      try {
        // Endpoint ligero y autenticado: basta con que responda JSON.
        final response = await client._dio.get<Map<String, dynamic>>(
          '/organization/name',
          options: Options(validateStatus: (s) => s != null && s < 500),
        );
        final contentType =
            response.headers.value(Headers.contentTypeHeader) ?? '';
        if (contentType.contains('application/json')) return candidate;
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        final contentType =
            e.response?.headers.value(Headers.contentTypeHeader) ?? '';
        if ((status == 401 || status == 403) &&
            contentType.contains('application/json')) {
          return candidate; // API encontrada; token inválido.
        }
        // Otros errores: siguiente candidato.
      } catch (_) {
        // Error no-Dio (p. ej. TypeError al tratar HTML): siguiente
        // candidato, no abortar el resto (review Kody, PR #18).
      }
    }
    return null;
  }

  /// Convierte el cuerpo de una respuesta de listado en registros.
  ///
  /// Acepta array en raíz o envuelto en `data`. Si la instancia devolvió
  /// HTML/texto (URL de API mal configurada), lanza un error claro en vez
  /// de un casteo opaco (bug de la v1.0.0).
  List<Map<String, dynamic>> _records(Object? body) {
    if (body is String) {
      throw DioException(
        requestOptions: RequestOptions(path: '/'),
        message: 'La instancia devolvió texto/HTML en vez de JSON: la URL '
            'de la API probablemente apunta a la interfaz web. Usa la URL '
            'de la API (ej. https://dominio/api).',
      );
    }
    if (body is List<dynamic>) {
      return body
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (body is Map) {
      final data = body['data'];
      if (data is List<dynamic>) {
        return data
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }
    return const [];
  }

  /// `POST /auth/login` — devuelve el access token si las credenciales son
  /// válidas, `null` si la instancia rechaza el login (4xx).
  Future<String?> login({
    required String email,
    required String password,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'email': email, 'password': password},
    );
    if (response.statusCode != null && response.statusCode! < 300) {
      final data = response.data;
      return data?['accessToken']?.toString() ??
          data?['access_token']?.toString() ??
          data?['token']?.toString();
    }
    return null;
  }

  /// Garantiza respuesta 2xx: con `validateStatus` permitiendo <500, un
  /// 401/404 llegaría aquí como respuesta y se trataría como éxito
  /// (review Kody, PR #5).
  void _requireOk(Response<dynamic> response) {
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw DioException.badResponse(
        statusCode: status,
        requestOptions: response.requestOptions,
        response: response,
      );
    }
  }

  /// `GET /pull-requests/executions` — lista de PRs revisados por Kody.
  Future<List<PullRequest>> fetchPullRequests({int limit = 50}) async {
    final response = await _dio.get<dynamic>(
      '/pull-requests/executions',
      queryParameters: {'limit': limit},
    );
    _requireOk(response);
    final records = _records(response.data);
    return records.map(PullRequest.fromJson).toList();
  }

  /// `GET /pull-requests/suggestions?prUrl=…&repositoryId=…&prNumber=…` —
  /// sugerencias de review agrupadas por fichero y a nivel de PR
  /// (PullRequestSuggestionsResponseDto).
  ///
  /// El PR se identifica con [prUrl] o con [repositoryId]+[prNumber]
  /// (docs del endpoint); si no hay forma de identificarlo lanza
  /// [ArgumentError].
  Future<PRSuggestions> fetchSuggestions({
    String? prUrl,
    String? repositoryId,
    int? prNumber,
  }) async {
    final identifiable =
        (prUrl != null && prUrl.isNotEmpty) ||
        (repositoryId != null &&
            repositoryId.isNotEmpty &&
            prNumber != null);
    if (!identifiable) {
      throw ArgumentError(
        'Se requiere prUrl, o repositoryId + prNumber, para identificar el PR',
      );
    }

    final response = await _dio.get<Map<String, dynamic>>(
      '/pull-requests/suggestions',
      queryParameters: {
        if (prUrl != null && prUrl.isNotEmpty) 'prUrl': prUrl,
        if (repositoryId != null && repositoryId.isNotEmpty)
          'repositoryId': repositoryId,
        if (prNumber != null) 'prNumber': '$prNumber',
        'format': 'json',
      },
    );
    _requireOk(response);

    // Respuesta tolerante: el interceptor global puede envolver el payload
    // en `data` (ApiResponseBaseDto) o devolverlo en la raíz.
    final body = response.data ?? const {};
    final payload = (body['data'] as Map<String, dynamic>?) ?? body;
    final groups = (payload['suggestions'] as Map<String, dynamic>?) ?? const {};
    List<Suggestion> parse(Object? list) =>
        (list as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(Suggestion.fromJson)
            .toList();

    return PRSuggestions(
      files: parse(groups['files']),
      prLevel: parse(groups['prLevel']),
    );
  }

  /// `GET /usage/tokens/overview?startDate=…&endDate=…` — resumen de
  /// consumo de tokens del periodo (UsageOverviewReportContract): totales,
  /// coste, serie diaria y desglose por modelo.
  Future<UsageOverview> fetchUsageOverview({
    required String startDate,
    required String endDate,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/usage/tokens/overview',
      queryParameters: {
        'startDate': startDate,
        'endDate': endDate,
        'timezone': 'UTC',
      },
    );
    _requireOk(response);
    final body = response.data ?? const {};
    // Tolerante al wrapper ApiResponseBaseDto (`data`) o payload en raíz.
    final payload = (body['data'] as Map<String, dynamic>?) ?? body;
    return UsageOverview.fromJson(payload);
  }

  /// `GET /issues` — issues de seguridad/calidad detectados por Kody
  /// (IssueDto[], tolerante al wrapper `data`). Filtros opcionales.
  Future<List<Issue>> fetchIssues({String? status, String? severity}) async {
    final response = await _dio.get<dynamic>(
      '/issues',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (severity != null && severity.isNotEmpty) 'severity': severity,
      },
    );
    _requireOk(response);
    return _records(response.data).map(Issue.fromJson).toList();
  }

  /// `GET /organization-parameters/find-by-key?key=…` — parámetro de
  /// organización genérico, tolerante al wrapper `data`. Devuelve `null`
  /// si no existe (404).
  ///
  /// Nota: con `validateStatus` admitiendo <500, un 404 NO lanza
  /// DioException — llega como respuesta y debe chequearse por statusCode
  /// antes de `_requireOk` (review Kody, PR #10).
  Future<Map<String, dynamic>?> fetchOrganizationParam(String key) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/organization-parameters/find-by-key',
      queryParameters: {'key': key},
    );
    if (response.statusCode == 404) return null;
    _requireOk(response);
    final body = response.data ?? const {};
    final payload = (body['data'] as Map<String, dynamic>?) ?? body;
    final configValue =
        (payload['configValue'] as Map<String, dynamic>?) ?? const {};
    if (configValue.isEmpty) return null;
    return configValue;
  }

  /// Configuración de review de la organización (modo + umbral).
  Future<ReviewSettings?> fetchReviewSettings() async {
    final config = await fetchOrganizationParam('review_mode_config');
    if (config == null) return null;
    return ReviewSettings.fromJson(config);
  }

  /// `GET /organization-parameters/find-by-key?key=byok_config` — config
  /// BYOK de la organización (credenciales + modelos).
  Future<ByokConfig?> fetchByokConfig() async {
    final configValue = await fetchOrganizationParam('byok_config');
    if (configValue == null) return null;
    return ByokConfig.fromJson(configValue);
  }

  /// `GET /organization-parameters/list-providers` — proveedores soportados.
  Future<List<ByokProvider>> fetchByokProviders() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/organization-parameters/list-providers',
    );
    _requireOk(response);
    final body = response.data ?? const {};
    final providers = (body['providers'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ByokProvider.fromJson)
        .toList();
    return providers;
  }

  /// `POST /organization-parameters/test-byok` — comprueba que una clave
  /// funciona. [apiKey] no se persiste aquí: solo viaja al test.
  Future<ByokTestResult> testByok({
    required String provider,
    required String apiKey,
    String? baseURL,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/organization-parameters/test-byok',
      data: {
        'provider': provider,
        'apiKey': apiKey,
        if (baseURL != null && baseURL.isNotEmpty) 'baseURL': baseURL,
      },
    );
    _requireOk(response);
    final body = response.data ?? const {};
    final payload = (body['data'] as Map<String, dynamic>?) ?? body;
    return ByokTestResult.fromJson(payload);
  }

  /// `GET /kody-rules/find-by-organization-id` — reglas activas de la
  /// organización (KodyRulesFindByOrgDataDto._rules).
  Future<List<KodyRule>> fetchOrgRules() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/kody-rules/find-by-organization-id',
    );
    _requireOk(response);
    final body = response.data ?? const {};
    final payload = (body['data'] as Map<String, dynamic>?) ?? body;
    final rules = (payload['_rules'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(KodyRule.fromJson)
        .toList();
    return rules;
  }

  /// `GET /kody-rules/find-library-kody-rules` — catálogo público de la
  /// Biblioteca, paginado (KodyRulesLibraryResponseDto).
  Future<RulesLibraryPage> fetchLibraryRules({int page = 1}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/kody-rules/find-library-kody-rules',
      queryParameters: {'page': '$page', 'limit': '20'},
    );
    _requireOk(response);
    final body = response.data ?? const {};
    final payload = (body['data'] as Map<String, dynamic>?) ?? body;
    return RulesLibraryPage.fromJson(payload);
  }

  /// `GET /organization/name` — nombre de la organización del usuario
  /// autenticado (ApiStringResponseDto).
  Future<String?> fetchOrganizationName() async {
    final response = await _dio.get<Map<String, dynamic>>('/organization/name');
    _requireOk(response);
    final body = response.data ?? const {};
    // Tolerante: `data` puede ser el nombre como String o un objeto con
    // `name` dentro (review Kody, PR #14); se descarta cualquier valor no
    // String para no mostrar un mapa en la UI.
    final data = body['data'];
    if (data is String && data.isNotEmpty) return data;
    if (data is Map<String, dynamic>) {
      final name = data['name'];
      return name is String && name.isNotEmpty ? name : null;
    }
    final name = body['name'];
    return name is String && name.isNotEmpty ? name : null;
  }

  /// `GET /cockpit/validate?organizationId=…` — ¿hay datos de cockpit y
  /// cuántos PRs? (CockpitValidation).
  Future<CockpitValidation?> fetchCockpitValidation({
    required String organizationId,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/cockpit/validate',
      queryParameters: {'organizationId': organizationId},
    );
    if (response.statusCode == 404) return null;
    _requireOk(response);
    final body = response.data ?? const {};
    final payload = (body['data'] as Map<String, dynamic>?) ?? body;
    if (payload.isEmpty) return null;
    return CockpitValidation.fromJson(payload);
  }

  /// `GET /security-scans?limit=…` — últimos escaneos profundos de los
  /// repositorios visibles (SecurityScanRecord[], tolerante al wrapper
  /// `data`).
  Future<List<SecurityScan>> fetchSecurityScans({int limit = 50}) async {
    final response = await _dio.get<dynamic>(
      '/security-scans',
      queryParameters: {'limit': '$limit'},
    );
    _requireOk(response);
    return _records(response.data).map(SecurityScan.fromJson).toList();
  }

  /// `GET /team/` — equipos de la organización autenticada
  /// (TeamListResponseDto).
  Future<List<Team>> fetchTeams() async {
    final response = await _dio.get<dynamic>('/team/');
    _requireOk(response);
    return _records(response.data).map(Team.fromJson).toList();
  }

  /// `GET /code-management/repositories/selected?teamId=…` — repositorios
  /// seleccionados del equipo (CodeManagementRepositoriesResponseDto).
  ///
  /// Pagina en bucle (100/página) hasta agotar resultados para no truncar
  /// equipos grandes (review Kody, PR #12), con tope de seguridad de 10
  /// páginas.
  Future<List<CodeRepository>> fetchSelectedRepositories(
    String teamId,
  ) async {
    final repos = <CodeRepository>[];
    const perPage = 100;
    const maxPages = 10;
    for (var page = 1; page <= maxPages; page++) {
      final response = await _dio.get<dynamic>(
        '/code-management/repositories/selected',
        queryParameters: {
          'teamId': teamId,
          'page': '$page',
          'perPage': '$perPage',
        },
      );
      _requireOk(response);
      final batch = _parseRepositories(response.data);
      repos.addAll(batch);
      if (batch.length < perPage) break;
    }
    return repos;
  }

  /// Extrae la lista de repos de las variantes de shape conocidas:
  /// array en raíz, en `data` o en `repositories`.
  List<CodeRepository> _parseRepositories(Object? body) {
    List<dynamic> raw = const [];
    if (body is List<dynamic>) {
      raw = body;
    } else if (body is Map<String, dynamic>) {
      final payload = (body['data'] as Map<String, dynamic>?) ?? body;
      if (payload['data'] is List<dynamic>) {
        raw = payload['data'] as List<dynamic>;
      } else if (payload['repositories'] is List<dynamic>) {
        raw = payload['repositories'] as List<dynamic>;
      }
    }
    return raw
        .whereType<Map<String, dynamic>>()
        .map(CodeRepository.fromJson)
        .toList();
  }
}
