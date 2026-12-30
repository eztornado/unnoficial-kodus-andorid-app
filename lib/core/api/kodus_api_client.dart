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
/// Resultado de `KodusApiClient.probeApiBase`: URL del API detectada (o
/// null) más diagnóstico del fallo para mostrar un mensaje accionable en
/// onboarding.
class ApiProbeResult {
  const ApiProbeResult({this.apiBase, this.redirectedToWebLogin = false});

  /// URL base del API detectada. `null` si ningún candidato respondió
  /// como API.
  final String? apiBase;

  /// Algún candidato fue redirigido (3xx) a una página de login del
  /// panel web: el proxy oculta el API detrás de la sesión del navegador
  /// (Auth.js/NextAuth) y el Bearer de la app nunca pasará. En Kodus
  /// self-hosted el API (NestJS) corre aparte del web y debe exponerse
  /// en el proxy propio.
  final bool redirectedToWebLogin;
}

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

  /// Detecta si la redirección apunta al login del panel web. Se compara
  /// la RUTA del Location (host y query fuera) con rutas de login ancladas
  /// al inicio: así un `/auth/login` del propio API o un dominio que
  /// contenga 'login'/'authjs' no dan falso positivo (review Kody, PR #20).
  static bool _looksLikeWebLoginRedirect(String location) {
    final path = (Uri.tryParse(location)?.path ?? location).toLowerCase();
    const loginRoutes = ['/sign-in', '/signin', '/sign_in', '/login'];
    return loginRoutes.any(path.startsWith);
  }

  /// Bases candidatas para alcanzar el API de una instancia: la URL
  /// indicada y, si acaba en '/api', también la raíz del host (el API
  /// self-hosted puede vivir en cualquiera de las dos — caso
  /// kodus-api.reigreengroup.com). La usan `probeApiBase` y el login por
  /// credenciales (review Kody, PR #21).
  static List<String> apiCandidateBases(String baseUrl) {
    final normalized = normalizeBaseUrl(baseUrl);
    final bases = <String>[normalized];
    final stripped = normalized.replaceFirst(RegExp(r'/api$'), '');
    if (stripped.isNotEmpty && stripped != normalized) bases.add(stripped);
    return bases;
  }

  static Future<ApiProbeResult> probeApiBase({
    required String baseUrl,
    required String token,
  }) async {
    final normalized = normalizeBaseUrl(baseUrl);
    var redirectedToWebLogin = false;
    // Compone candidatos deduplicados y sin dobles '/api/api': un base que
    // ya acaba en /api combinado con el path '/api' no existe en ningún
    // despliegue y un WAF que responda 401/403 JSON bajo /api/* podría
    // hacerlo pasar por válido (review Kody, PR #20). Orden original
    // primero (el caso proxy más común), raíz sin sufijo después.
    final candidates = <String>[];
    for (final base in apiCandidateBases(normalized)) {
      for (final path in _apiCandidatePaths) {
        final candidate = '$base$path';
        if (candidate.endsWith('/api/api')) continue;
        if (!candidates.contains(candidate)) candidates.add(candidate);
      }
    }
    for (final candidate in candidates) {
      final client = KodusApiClient(baseUrl: candidate, token: token);
      try {
        // Sin seguir redirecciones: si el proxy manda el API al login del
        // panel web (307 → /sign-in) se detecta aquí en vez de descargar
        // HTML y fallar con un TypeError opaco (depuración self-hosted).
        final response = await client._dio.get<dynamic>(
          '/organization/name',
          options: Options(
            validateStatus: (s) => s != null && s < 500,
            followRedirects: false,
            maxRedirects: 0,
          ),
        );
        final status = response.statusCode ?? 0;
        if (status >= 300 && status < 400) {
          // dio no expone Headers.locationHeader: literal 'location'.
          final location = response.headers.value('location') ?? '';
          if (_looksLikeWebLoginRedirect(location)) {
            redirectedToWebLogin = true;
          }
          continue; // siguiente candidato.
        }
        // Endpoint ligero y autenticado: la ruta debe EXISTIR. Los 404
        // de NestJS también van en JSON ("Cannot GET ..."), así que solo
        // se aceptan 2xx (responde) o 401/403 (existe y rechaza el token
        // de prueba); un 404 JSON debe seguir probando candidatos.
        final ok = status >= 200 && status < 300;
        final authRejected = status == 401 || status == 403;
        final contentType =
            response.headers.value(Headers.contentTypeHeader) ?? '';
        if ((ok || authRejected) &&
            contentType.contains('application/json')) {
          return ApiProbeResult(apiBase: candidate);
        }
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        final contentType =
            e.response?.headers.value(Headers.contentTypeHeader) ?? '';
        if ((status == 401 || status == 403) &&
            contentType.contains('application/json')) {
          // API encontrada; token inválido.
          return ApiProbeResult(apiBase: candidate);
        }
        // Otros errores: siguiente candidato.
      } catch (_) {
        // Error no-Dio (p. ej. TypeError al tratar HTML): siguiente
        // candidato, no abortar el resto (review Kody, PR #18).
      }
    }
    return ApiProbeResult(
      apiBase: null,
      redirectedToWebLogin: redirectedToWebLogin,
    );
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
      // API 2.2.13: los executions van doble-envueltos:
      // {data: {data: [items], pagination}} (depuración kodus-api…).
      if (data is Map) {
        final inner = data['data'];
        if (inner is List<dynamic>) {
          return inner
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    }
    return const [];
  }

  /// `true` si el cuerpo tiene pinta de HTML (login del panel web, SPA…).
  static bool _looksLikeHtml(String body) => RegExp(
        r'<\s*(!doctype|html)',
        caseSensitive: false,
      ).hasMatch(body);

  /// Garantiza que el cuerpo es un objeto JSON, con error claro si no.
  ///
  /// Con `get<Map<String, dynamic>>` dio lanza un `TypeError` opaco
  /// (`type 'String' is not a subtype…`) cuando el cuerpo no es un objeto:
  /// típicamente el HTML del login del panel web que devuelve el proxy al
  /// seguir una redirección 307 (caso kodus.reigreengroup.com, Auth.js).
  /// Se traduce a un mensaje accionable en vez del `DioException [unknown]`.
  Map<String, dynamic> _jsonObject(Object? body, {String path = '/'}) {
    if (body is Map<String, dynamic>) return body;
    if (body is Map) return Map<String, dynamic>.from(body);
    if (body is String) {
      final isHtml = _looksLikeHtml(body);
      throw DioException(
        requestOptions: RequestOptions(path: path),
        message: isHtml
            ? 'La instancia devolvió HTML (página de login del panel web) '
                'en vez de JSON: la URL configurada apunta a la interfaz web, '
                'no al API. En Kodus self-hosted el API (NestJS) corre aparte '
                'del web y debe exponerse en el proxy propio (ej. '
                'https://dominio/api → api:3001) sin la sesión del panel.'
            : 'La instancia devolvió texto en vez de JSON: la URL de la API '
                'probablemente apunta a la interfaz web. Usa la URL del API '
                '(ej. https://dominio/api).',
      );
    }
    throw DioException(
      requestOptions: RequestOptions(path: path),
      message: 'La instancia devolvió una respuesta no reconocida en $path.',
    );
  }

  /// Payload tolerante al wrapper ApiResponseBaseDto: si `data` existe y es
  /// objeto se usa; si no, el cuerpo entero. Sin casts `as` que lancen un
  /// TypeError opaco cuando la instancia devuelve `data` no-objeto.
  Map<String, dynamic> _payload(Map<String, dynamic> body) {
    final data = body['data'];
    return data is Map<String, dynamic> ? data : body;
  }

  /// `POST /auth/login` — devuelve el access token si las credenciales son
  /// válidas, `null` si la instancia rechaza el login (4xx).
  Future<String?> login({
    required String email,
    required String password,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        '/auth/login',
        data: {'email': email, 'password': password},
      );
    } on DioException catch (e) {
      // Defensiva: con clientes sin validateStatus amplio, un 4xx llega
      // como excepción. Credenciales rechazadas → null (el onboarding
      // muestra 'Credenciales incorrectas'); otros errores se re-lanzan
      // (review Kody, PR #21).
      final status = e.response?.statusCode ?? 0;
      if (status >= 400 && status < 500) return null;
      rethrow;
    }
    if (response.statusCode != null && response.statusCode! < 300) {
      // Tolerante al wrapper ApiResponseBaseDto: el API envuelve el
      // accessToken/refreshToken en `data` (verificado en 2.2.13: 201 con
      // 944 B), aunque en algunas versiones puede venir en la raíz.
      final body = _jsonObject(
        response.data ?? const {},
        path: '/auth/login',
      );
      final payload = _payload(body);
      return payload['accessToken']?.toString() ??
          payload['access_token']?.toString() ??
          payload['token']?.toString() ??
          body['accessToken']?.toString() ??
          body['access_token']?.toString() ??
          body['token']?.toString();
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

  /// `GET /pull-requests/executions?teamId=…` — ejecuciones de review por PR.
  ///
  /// El API 2.2.13 filtra por EQUIPO: sin `teamId` devuelve siempre vacío
  /// (verificado en producción: 0 items sin teamId, 50 con él; la web pasa
  /// el teamId del panel). Se consultan los equipos de la organización y se
  /// fusionan resultados hasta el límite; si no hay equipos o falla la
  /// consulta, se reintenta la query simple por compatibilidad con
  /// versiones antiguas del API.
  Future<List<PullRequest>> fetchPullRequests({
    int limit = 100,
    int page = 1,
    Map<String, String> filters = const {},
  }) {
    return _fetchExecutions(limit: limit, page: page, extraQuery: filters);
  }

  /// `GET /pull-requests/executions` filtrado por repositorio y número de PR
  /// — historial de runs de un PR concreto (pantalla de detalle de Review).
  Future<List<PullRequest>> fetchPullRequestRuns({
    required String repositoryId,
    required int prNumber,
    int limit = 50,
  }) {
    return _fetchExecutions(
      limit: limit,
      extraQuery: {
        'repositoryId': repositoryId,
        'pullRequestNumber': '$prNumber',
      },
    );
  }

  Future<List<PullRequest>> _fetchExecutions({
    required int limit,
    int page = 1,
    Map<String, String> extraQuery = const {},
  }) async {
    List<Team> teams;
    try {
      teams = await fetchTeams();
    } catch (_) {
      teams = const [];
    }
    // Solo equipos con id real: Team.fromJson usa 'unknown' por defecto y
    // repetiría teamId=unknown sin error visible (review Kody, PR #25).
    final validTeams = teams
        .where((t) => t.id.isNotEmpty && t.id != 'unknown')
        .toList();
    if (validTeams.isEmpty) {
      // Compatibilidad: API antiguo sin filtro de equipo.
      final response = await _dio.get<dynamic>(
        '/pull-requests/executions',
        queryParameters: {'limit': limit, 'page': page, ...extraQuery},
      );
      _requireOk(response);
      final records = _records(response.data);
      return records.map(PullRequest.fromJson).toList();
    }

    // Peticiones en PARALELO, una por equipo (review Kody, PR #26). Si un
    // equipo falla (4xx/5xx o cuerpo no parseable) no rompe el resto; solo
    // si NINGUNO devuelve un cuerpo parseable se propaga el error para no
    // silenciar respuestas inválidas.
    Object? firstError;
    StackTrace? firstStack;
    final results = await Future.wait<({List<PullRequest> prs, bool parseOk})>(
      validTeams.map((team) async {
        try {
          final response = await _dio.get<dynamic>(
            '/pull-requests/executions',
            queryParameters: {
              'teamId': team.id,
              'limit': limit,
              'page': page,
              ...extraQuery,
            },
          );
          _requireOk(response);
          return (
            prs: _records(response.data).map(PullRequest.fromJson).toList(),
            parseOk: true,
          );
        } catch (e, st) {
          firstError ??= e;
          firstStack ??= st;
          return (prs: const <PullRequest>[], parseOk: false);
        }
      }),
    );
    final merged = <String, PullRequest>{};
    for (final r in results) {
      for (final pr in r.prs) {
        merged.putIfAbsent(pr.id, () => pr);
      }
    }
    if (merged.isEmpty && firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStack!);
    }
    return merged.values.take(limit).toList();
  }

  /// `GET /pull-requests/executions/totals` + `/summary` — los chips del
  /// panel de PRs (total de ejecuciones/PRs y los contadores diarios).
  /// Las dos peticiones van en paralelo (review Kody, PR #26).
  Future<PullRequestStats> fetchPullRequestStats({
    required String teamId,
  }) async {
    final responses = await Future.wait<Map<String, dynamic>>([
      _getJson('/pull-requests/executions/totals', {'teamId': teamId}),
      _getJson('/pull-requests/executions/summary', {'teamId': teamId}),
    ]);

    final totals = _payload(responses[0]);
    final summary = _payload(responses[1]);
    int readInt(Map m, String k) =>
        (m[k] is num) ? (m[k] as num).toInt() : 0;

    return PullRequestStats(
      totalExecutions: readInt(totals, 'totalItems'),
      distinctPrs: readInt(totals, 'distinctPrTotal'),
      reviewedToday: readInt(summary, 'reviewedToday'),
      needsAttention: readInt(summary, 'needsAttention'),
      erroredToday: readInt(summary, 'erroredToday'),
      awaitingReview: readInt(summary, 'awaitingReview'),
    );
  }

  /// GET JSON con validación de estado, helper interno de los endpoints
  /// de lectura.
  Future<Map<String, dynamic>> _getJson(
    String path,
    Map<String, String> query,
  ) async {
    final response = await _dio.get<Map<String, dynamic>>(
      path,
      queryParameters: query,
    );
    _requireOk(response);
    return response.data ?? const {};
  }

  /// Stats de PRs resolviendo el primer equipo válido de la organización
  /// (el executions del 2.2.13 necesita teamId — depuración kodus-api…).
  /// Un teamId 'unknown' dejaría los chips en estado de error (review
  /// Kody, PR #26).
  Future<PullRequestStats> fetchPullRequestStatsForOrg() async {
    final teams = await fetchTeams();
    final validTeams = teams
        .where((t) => t.id.isNotEmpty && t.id != 'unknown')
        .toList();
    if (validTeams.isEmpty) return const PullRequestStats();
    return fetchPullRequestStats(teamId: validTeams.first.id);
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

    final response = await _dio.get<dynamic>(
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
    final body = _jsonObject(
      response.data ?? const {},
      path: '/pull-requests/suggestions',
    );
    final payload = _payload(body);
    final groupsRaw = payload['suggestions'];
    final groups = groupsRaw is Map<String, dynamic>
        ? groupsRaw
        : <String, dynamic>{};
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
    final response = await _dio.get<dynamic>(
      '/usage/tokens/overview',
      queryParameters: {
        'startDate': startDate,
        'endDate': endDate,
        'timezone': 'UTC',
      },
    );
    _requireOk(response);
    // Tolerante al wrapper ApiResponseBaseDto (`data`) o payload en raíz.
    final body = _jsonObject(
      response.data ?? const {},
      path: '/usage/tokens/overview',
    );
    final payload = _payload(body);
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
    final response = await _dio.get<dynamic>(
      '/organization-parameters/find-by-key',
      queryParameters: {'key': key},
    );
    if (response.statusCode == 404) return null;
    _requireOk(response);
    final body = _jsonObject(
      response.data ?? const {},
      path: '/organization-parameters/find-by-key',
    );
    final payload = _payload(body);
    final configRaw = payload['configValue'];
    final configValue =
        configRaw is Map<String, dynamic> ? configRaw : <String, dynamic>{};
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
    final response = await _dio.get<dynamic>(
      '/organization-parameters/list-providers',
    );
    _requireOk(response);
    final body = _jsonObject(
      response.data ?? const {},
      path: '/organization-parameters/list-providers',
    );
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
    final response = await _dio.post<dynamic>(
      '/organization-parameters/test-byok',
      data: {
        'provider': provider,
        'apiKey': apiKey,
        if (baseURL != null && baseURL.isNotEmpty) 'baseURL': baseURL,
      },
    );
    _requireOk(response);
    final body = _jsonObject(
      response.data ?? const {},
      path: '/organization-parameters/test-byok',
    );
    final payload = _payload(body);
    return ByokTestResult.fromJson(payload);
  }

  /// `GET /kody-rules/find-by-organization-id` — reglas activas de la
  /// organización (KodyRulesFindByOrgDataDto._rules).
  Future<List<KodyRule>> fetchOrgRules() async {
    final response = await _dio.get<dynamic>(
      '/kody-rules/find-by-organization-id',
    );
    _requireOk(response);
    final body = _jsonObject(
      response.data ?? const {},
      path: '/kody-rules/find-by-organization-id',
    );
    final payload = _payload(body);
    final rules = (payload['_rules'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(KodyRule.fromJson)
        .toList();
    return rules;
  }

  /// `GET /kody-rules/find-library-kody-rules` — catálogo público de la
  /// Biblioteca, paginado (KodyRulesLibraryResponseDto).
  Future<RulesLibraryPage> fetchLibraryRules({int page = 1}) async {
    final response = await _dio.get<dynamic>(
      '/kody-rules/find-library-kody-rules',
      queryParameters: {'page': '$page', 'limit': '20'},
    );
    _requireOk(response);
    final body = _jsonObject(
      response.data ?? const {},
      path: '/kody-rules/find-library-kody-rules',
    );
    final payload = _payload(body);
    return RulesLibraryPage.fromJson(payload);
  }

  /// `GET /organization/name` — nombre de la organización del usuario
  /// autenticado (ApiStringResponseDto).
  ///
  /// Tolerante a variantes del contrato: objeto con `data`/`name` o un
  /// string JSON pelado (observado en instancias self-hosted con versiones
  /// distintas del ApiStringResponseDto).
  Future<String?> fetchOrganizationName() async {
    final response = await _dio.get<dynamic>('/organization/name');
    _requireOk(response);
    final body = response.data;
    if (body is String && body.isNotEmpty && !_looksLikeHtml(body)) {
      // String pelado del ApiStringResponseDto: SOLO si la instancia lo
      // sirvió como JSON (variante JSON del DTO). Un text/plain puede ser
      // un cuerpo de error del proxy y mostrarlo como nombre de
      // organización sería engañoso (review Kody, PR #21): cae en
      // _jsonObject → error accionable.
      final contentType =
          response.headers.value(Headers.contentTypeHeader) ?? '';
      if (contentType.contains('json')) return body;
    }
    // Tolerante: `data` puede ser el nombre como String o un objeto con
    // `name` dentro (review Kody, PR #14); se descarta cualquier valor no
    // String para no mostrar un mapa en la UI.
    final map = _jsonObject(body ?? const {}, path: '/organization/name');
    final data = map['data'];
    if (data is String && data.isNotEmpty) return data;
    if (data is Map<String, dynamic>) {
      final name = data['name'];
      return name is String && name.isNotEmpty ? name : null;
    }
    final name = map['name'];
    return name is String && name.isNotEmpty ? name : null;
  }

  /// `GET /cockpit/validate?organizationId=…` — ¿hay datos de cockpit y
  /// cuántos PRs? (CockpitValidation).
  Future<CockpitValidation?> fetchCockpitValidation({
    required String organizationId,
  }) async {
    final response = await _dio.get<dynamic>(
      '/cockpit/validate',
      queryParameters: {'organizationId': organizationId},
    );
    if (response.statusCode == 404) return null;
    _requireOk(response);
    final body = _jsonObject(
      response.data ?? const {},
      path: '/cockpit/validate',
    );
    final payload = _payload(body);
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
  List<Team>? _teamsCache;
  DateTime? _teamsCacheAt;

  /// `GET /team/` — equipos de la organización, con caché de 5 min para no
  /// repetir la llamada dos veces por refresco (login de PRs + stats de
  /// chips — review Kody, PR #26).
  Future<List<Team>> fetchTeams({bool forceRefresh = false}) async {
    final cacheValid =
        _teamsCache != null &&
        _teamsCacheAt != null &&
        DateTime.now().difference(_teamsCacheAt!) <
            const Duration(minutes: 5);
    if (!forceRefresh && cacheValid) return _teamsCache!;
    final response = await _dio.get<dynamic>('/team/');
    _requireOk(response);
    final teams = _records(response.data).map(Team.fromJson).toList();
    _teamsCache = teams;
    _teamsCacheAt = DateTime.now();
    return teams;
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
      final payload = _payload(body);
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
