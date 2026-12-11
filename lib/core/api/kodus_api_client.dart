import 'package:dio/dio.dart';

import '../models/pull_request.dart';
import '../models/suggestion.dart';

/// Cliente HTTP para la API de una instancia Kodus (self-hosted o Kodus Cloud).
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

  /// `true` para localhost, 127.0.0.1 o rangos privados (LAN self-hosted).
  static bool _isPrivateOrLocal(String host) {
    final h = host.toLowerCase();
    return h == 'localhost' ||
        h == '127.0.0.1' ||
        h.startsWith('10.') ||
        h.startsWith('192.168.') ||
        RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(h);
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
    final response = await _dio.get<List<dynamic>>(
      '/pull-requests/executions',
      queryParameters: {'limit': limit},
    );
    _requireOk(response);
    final data = response.data ?? const <dynamic>[];
    return data
        .whereType<Map<String, dynamic>>()
        .map(PullRequest.fromJson)
        .toList();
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
}
