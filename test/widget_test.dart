import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kodus_mobile/core/api/kodus_api_client.dart';
import 'package:kodus_mobile/core/api/jwt.dart';
import 'package:kodus_mobile/core/models/byok.dart';
import 'package:kodus_mobile/core/models/cockpit_validation.dart';
import 'package:kodus_mobile/core/models/issue.dart';
import 'package:kodus_mobile/core/models/kody_rule.dart';
import 'package:kodus_mobile/core/models/organization.dart';
import 'package:kodus_mobile/core/models/pull_request.dart';
import 'package:kodus_mobile/core/models/security_scan.dart';
import 'package:kodus_mobile/core/models/review_settings.dart';
import 'package:kodus_mobile/core/models/suggestion.dart';
import 'package:kodus_mobile/core/models/usage_overview.dart';
import 'package:kodus_mobile/core/storage/credentials_store.dart';
import 'package:kodus_mobile/core/storage/session_controller.dart';
import 'package:kodus_mobile/features/prs/pull_request_detail_screen.dart';
import 'package:kodus_mobile/notifications/notification_service.dart';
import 'package:kodus_mobile/notifications/pr_changes.dart';

void main() {
  /// Helper para construir PRs mínimos en los tests de snapshot/diff.
  PullRequest pr({required String id, required String state}) => PullRequest(
        id: id,
        title: 'PR $id',
        repository: 'kodus-ai',
        state: state,
        number: int.tryParse(id),
      );

  group('PullRequestRef.identifiable (fetchSuggestions)', () {
    test('identificable con url', () {
      expect(
        PullRequestRef(id: 'a', url: 'https://github.com/x/y/pull/1')
            .identifiable,
        isTrue,
      );
    });

    test('identificable con repositoryId + number', () {
      expect(
        PullRequestRef(id: 'a', repositoryId: 'repo-1', number: 7).identifiable,
        isTrue,
      );
    });

    test('no identificable sin url ni repositoryId, o sin number', () {
      expect(PullRequestRef(id: 'a').identifiable, isFalse);
      expect(
        PullRequestRef(id: 'a', repositoryId: 'repo-1').identifiable,
        isFalse,
      );
    });

    test('fetchSuggestions lanza ArgumentError si no hay identificación', () {
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        token: 'tok',
      );
      expect(
        () => client.fetchSuggestions(prNumber: 7),
        throwsArgumentError,
      );
    });
  });

  group('JWT: extractOrganizationId', () {
    String makeToken(Map<String, dynamic> payload) {
      String b64(Map<String, dynamic> m) =>
          base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
      return '${b64({'alg': 'HS256'})}.${b64(payload)}.firma';
    }

    test('extrae organization.uuid', () {
      final token = makeToken({
        'sub': 'user-1',
        'organization': {'uuid': 'org-abc'},
      });
      expect(extractOrganizationId(token), 'org-abc');
    });

    test('extrae organizationId plano', () {
      final token = makeToken({'sub': 'user-1', 'organizationId': 'org-xyz'});
      expect(extractOrganizationId(token), 'org-xyz');
    });

    test('devuelve null con token malformado o sin organización', () {
      expect(extractOrganizationId('no-es-un-jwt'), isNull);
      expect(extractOrganizationId(makeToken({'sub': 'u'})), isNull);
    });
  });

  group('BYOK: parseo de modelos', () {
    test('ByokProvider mapea flags y tolera ausencias', () {
      final p = ByokProvider.fromJson({
        'id': 'openai',
        'name': 'OpenAI',
        'requiresApiKey': 'true',
        'acceptsBaseUrl': false,
      });
      expect(p.id, 'openai');
      expect(p.name, 'OpenAI');
      expect(p.requiresApiKey, isTrue);
      expect(p.requiresBaseUrl, isFalse);
    });

    test('ByokConfig extrae credenciales y modelos', () {
      final config = ByokConfig.fromJson({
        'credentials': [
          {'id': 'cred-1', 'provider': 'openai', 'managed': false},
          {'id': 'cred-2', 'provider': 'kodus', 'managed': true},
        ],
        'models': [
          {'id': 'm-1', 'credentialId': 'cred-1', 'model': 'gpt-5'},
        ],
      });

      expect(config.credentials, hasLength(2));
      expect(config.credentials.first.provider, 'openai');
      expect(config.credentials.last.managed, isTrue);
      expect(config.models.single.model, 'gpt-5');
      expect(config.isEmpty, isFalse);
    });

    test('ByokConfig vacío no lanza', () {
      expect(ByokConfig.fromJson({}).isEmpty, isTrue);
    });

    test('ByokTestResult interpreta success/ok/valid', () {
      expect(ByokTestResult.fromJson({'success': true}).ok, isTrue);
      expect(ByokTestResult.fromJson({'ok': true}).ok, isTrue);
      expect(ByokTestResult.fromJson({'valid': true}).ok, isTrue);
      expect(ByokTestResult.fromJson({'success': false}).ok, isFalse);
    });
  });

  group('SecurityScan.fromJson (parseo tolerante)', () {
    test('mapea el shape de SecurityScanRecord', () {
      final scan = SecurityScan.fromJson({
        'uuid': 'scan-1',
        'repository': {'fullName': 'org/kodus-ai'},
        'status': 'completed',
        'mode': 'incremental',
        'modelName': 'openai:gpt-5',
        'units': [{}, {}, {}],
        'progress': [
          {'state': 'done'},
          {'state': 'done'},
          {'state': 'pending'},
        ],
        'outcome': {'created': 4, 'stillOpen': 2},
        'spend': {'usd': 1.25},
        'finishedAt': '2026-12-11T03:00:00.000Z',
      });

      expect(scan.id, 'scan-1');
      expect(scan.repository, 'org/kodus-ai');
      expect(scan.statusLabel, 'COMPLETADO');
      expect(scan.unitsTotal, 3);
      expect(scan.unitsDone, 2);
      expect(scan.progressFraction, closeTo(2 / 3, 0.001));
      expect(scan.findingsCreated, 4);
      expect(scan.findingsStillOpen, 2);
      expect(scan.spendUsd, 1.25);
    });

    test('payload vacío no lanza y queda sin progreso', () {
      final scan = SecurityScan.fromJson({});
      expect(scan.repository, 'repositorio');
      expect(scan.unitsTotal, 0);
      expect(scan.progressFraction, isNull);
    });
  });

  group('Organización: Team y CodeRepository (parseo tolerante)', () {
    test('Team mapea uuid y name', () {
      final t = Team.fromJson({'uuid': 'team-1', 'name': 'Plataforma'});
      expect(t.id, 'team-1');
      expect(t.name, 'Plataforma');
    });

    test('CodeRepository mapea el DTO completo', () {
      final r = CodeRepository.fromJson({
        'id': 'repo-1',
        'name': 'kodus-ai',
        'full_name': 'org/kodus-ai',
        'http_url': 'https://github.com/org/kodus-ai',
        'language': 'TypeScript',
        'visibility': 'private',
        'selected': true,
        'default_branch': 'main',
      });
      expect(r.id, 'repo-1');
      expect(r.fullName, 'org/kodus-ai');
      expect(r.selected, isTrue);
      expect(r.language, 'TypeScript');
    });

    test('CodeRepository con payload vacío no lanza', () {
      final r = CodeRepository.fromJson({});
      expect(r.selected, isFalse);
      expect(r.name, 'Sin nombre');
    });
  });

  group('_records / HTML en respuesta de API (bug v1.0.0)', () {
    test('fetchPullRequests lanza error claro si la instancia devuelve HTML', () async {
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        token: 'tok',
        dio: Dio()
          ..httpClientAdapter = _HtmlAdapter(),
      );
      expect(
        () => client.fetchPullRequests(),
        throwsA(
          isA<DioException>().having(
            (e) => e.message,
            'message',
            contains('interfaz web'),
          ),
        ),
      );
    });
  });

  group('cuerpo no-JSON en endpoints de objeto (bug Cockpit self-hosted)', () {
    test('login devuelve el accessToken con credenciales válidas', () async {
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        dio: Dio()..httpClientAdapter = _JsonMapAdapter({'accessToken': 'jwt-123'}),
      );
      expect(
        await client.login(email: 'a@b.c', password: 'p'),
        'jwt-123',
      );
    });

    test('login extrae accessToken del wrapper data (respuesta 2.2.13)',
        () async {
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        dio: Dio()..httpClientAdapter = _JsonMapAdapter({
          'data': {'accessToken': 'jwt-wrapped', 'refreshToken': 'rt'},
        }),
      );
      expect(
        await client.login(email: 'a@b.c', password: 'p'),
        'jwt-wrapped',
      );
    });

    test('login devuelve null cuando la instancia rechaza las credenciales',
        () async {
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        dio: Dio(
          // Misma política que el cliente normal: los 4xx llegan como
          // respuesta, no como excepción.
          BaseOptions(
            validateStatus: (status) => status != null && status < 500,
          ),
        )..httpClientAdapter = _JsonMapAdapter(
            {'statusCode': 401, 'message': 'api.users.unauthorized'},
            401,
          ),
      );
      expect(await client.login(email: 'a@b.c', password: 'bad'), isNull);
    });

    test('login con Dio estricto también devuelve null en 401', () async {
      // Defensiva: aunque el validateStatus sea el de por defecto, login
      // traduce los 4xx en null en vez de propagar la excepción.
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        dio: Dio()..httpClientAdapter = _JsonMapAdapter(
          {'statusCode': 401, 'message': 'api.users.unauthorized'},
          401,
        ),
      );
      expect(await client.login(email: 'a@b.c', password: 'bad'), isNull);
    });

    test('fetchOrganizationName acepta un string JSON pelado', () async {
      // Variante del ApiStringResponseDto observada en self-hosted.
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        token: 'tok',
        dio: Dio()..httpClientAdapter = _JsonStringAdapter('Equipo Reigreen'),
      );
      expect(await client.fetchOrganizationName(), 'Equipo Reigreen');
    });

    test('fetchOrganizationName rechaza text/plain (podría ser un error del proxy)',
        () async {
      // review Kody PR #21: un cuerpo text/plain puede ser un error del
      // proxy; mostrarlo como nombre de organización sería engañoso.
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        token: 'tok',
        dio: Dio()
          ..httpClientAdapter = _JsonStringAdapter(
            'Unauthorized',
            'text/plain; charset=utf-8',
          ),
      );
      expect(
        () => client.fetchOrganizationName(),
        throwsA(
          isA<DioException>().having(
            (e) => e.message,
            'message',
            contains('interfaz web'),
          ),
        ),
      );
    });

    test('fetchOrganizationName con HTML lanza error accionable, no TypeError',
        () async {
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        token: 'tok',
        dio: Dio()..httpClientAdapter = _HtmlAdapter(),
      );
      expect(
        () => client.fetchOrganizationName(),
        throwsA(
          isA<DioException>().having(
            (e) => e.message,
            'message',
            contains('interfaz web'),
          ),
        ),
      );
    });

    test('fetchUsageOverview con HTML lanza error accionable', () async {
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        token: 'tok',
        dio: Dio()..httpClientAdapter = _HtmlAdapter(),
      );
      expect(
        () => client.fetchUsageOverview(
          startDate: '2026-11-12',
          endDate: '2026-12-12',
        ),
        throwsA(
          isA<DioException>().having(
            (e) => e.message,
            'message',
            contains('interfaz web'),
          ),
        ),
      );
    });
  });

  group('probeApiBase (onboarding self-hosted tras proxy)', () {
    test('detecta la redirección del proxy al login del panel web', () async {
      // Caso kodus.reigreengroup.com: Auth.js manda TODO al /sign-in del
      // panel y el Bearer de la app nunca pasa.
      final server = await _startServer((request) async {
        request.response.statusCode = 307;
        request.response.headers.set(HttpHeaders.locationHeader, '/sign-in');
        await request.response.close();
      });
      final result = await KodusApiClient.probeApiBase(
        baseUrl: 'http://127.0.0.1:${server.port}',
        token: 'tok',
      );
      expect(result.apiBase, isNull);
      expect(result.redirectedToWebLogin, isTrue);
      await server.close(force: true);
    });

    test('no marca como login web una redirección a una ruta del propio API',
        () async {
      // review Kody PR #20: '/auth/login' es una ruta del API (o un
      // redirect por trailing-slash), no del panel web.
      final server = await _startServer((request) async {
        request.response.statusCode = 307;
        request.response.headers.set(HttpHeaders.locationHeader, '/auth/login');
        await request.response.close();
      });
      final result = await KodusApiClient.probeApiBase(
        baseUrl: 'http://127.0.0.1:${server.port}',
        token: 'tok',
      );
      expect(result.apiBase, isNull);
      expect(result.redirectedToWebLogin, isFalse);
      await server.close(force: true);
    });

    test('encuentra el API bajo /api cuando responde JSON', () async {
      final server = await _startServer((request) async {
        if (request.uri.path == '/api/organization/name') {
          request.response.statusCode = 200;
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode({'data': 'org'}));
          await request.response.close();
        } else {
          // La raíz es el panel web: HTML sin JSON.
          request.response.statusCode = 200;
          request.response.headers.contentType = ContentType.html;
          request.response.write('<!DOCTYPE html><html></html>');
          await request.response.close();
        }
      });
      final result = await KodusApiClient.probeApiBase(
        baseUrl: 'http://127.0.0.1:${server.port}',
        token: 'tok',
      );
      expect(result.apiBase, 'http://127.0.0.1:${server.port}/api');
      expect(result.redirectedToWebLogin, isFalse);
      await server.close(force: true);
    });

    test('prueba la raíz del host si el usuario añadió /api de más', () async {
      // Caso kodus-api.reigreengroup.com: el API vive en la raíz del host
      // y el usuario configuró .../api → todas las rutas 404ean hasta que
      // el probe prueba la base sin el sufijo.
      final server = await _startServer((request) async {
        final exists = request.uri.path == '/organization/name';
        request.response.statusCode = exists ? 401 : 404;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({'message': exists ? 'Unauthorized' : 'Cannot GET'}),
        );
        await request.response.close();
      });
      final result = await KodusApiClient.probeApiBase(
        baseUrl: 'http://127.0.0.1:${server.port}/api',
        token: 'tok',
      );
      expect(result.apiBase, 'http://127.0.0.1:${server.port}');
      await server.close(force: true);
    });
  });

  group('KodyRule y LibraryRule (parseo tolerante)', () {
    test('KodyRule mapea el DTO de reglas de la org', () {
      final r = KodyRule.fromJson({
        'uuid': 'r-1',
        'title': 'Evita any en TypeScript',
        'rule': 'No usar el tipo any…',
        'severity': 'medium',
        'status': 'active',
        'scope': 'repo',
        'path': 'libs/api',
      });
      expect(r.id, 'r-1');
      expect(r.severity, 'medium');
      expect(r.path, 'libs/api');
    });

    test('LibraryRule mapea el DTO de la Biblioteca', () {
      final r = LibraryRule.fromJson({
        'uuid': 'lib-1',
        'title': 'Valida entradas',
        'rule': 'Validar siempre…',
        'why_is_this_important': 'Previene inyecciones',
        'severity': 'high',
        'language': 'typescript',
        'buckets': ['security', 'quality'],
        'positiveCount': 12,
        'negativeCount': '3',
        'good_example': 'zod.parse(x)',
        'bad_example': 'JSON.parse(x)',
      });
      expect(r.id, 'lib-1');
      expect(r.whyImportant, 'Previene inyecciones');
      expect(r.buckets, ['security', 'quality']);
      expect(r.positiveCount, 12);
      expect(r.negativeCount, 3);
    });

    test('RulesLibraryPage extrae reglas y paginación', () {
      final page = RulesLibraryPage.fromJson({
        'data': [
          {'uuid': 'lib-1', 'title': 'A', 'rule': 'b'},
        ],
        'pagination': {
          'currentPage': 2,
          'totalPages': 5,
          'totalItems': 98,
        },
      });
      expect(page.rules, hasLength(1));
      expect(page.currentPage, 2);
      expect(page.totalPages, 5);
      expect(page.hasMore, isTrue);
    });

    test('RulesLibraryPage también acepta el shape con wrapper y _rules', () {
      final page = RulesLibraryPage.fromJson({
        'data': {
          '_rules': [
            {'uuid': 'lib-2', 'title': 'B', 'rule': 'c'},
          ],
          'pagination': {'currentPage': 1, 'totalPages': 1, 'totalItems': 1},
        },
      });
      expect(page.rules, hasLength(1));
      expect(page.rules.first.id, 'lib-2');
      expect(page.hasMore, isFalse);
    });
  });

  group('ReviewSettings.fromJson (parseo tolerante)', () {
    test('mapea el shape documentado de review_mode_config', () {
      final s = ReviewSettings.fromJson({
        'mode': 'comment',
        'threshold': 'medium',
      });
      expect(s.mode, 'comment');
      expect(s.threshold, 'medium');
      expect(s.isEmpty, isFalse);
    });

    test('payload vacío → vacío', () {
      expect(ReviewSettings.fromJson({}).isEmpty, isTrue);
    });
  });

  group('Issue.fromJson (parseo tolerante)', () {
    test('mapea el shape del DTO real', () {
      final issue = Issue.fromJson({
        'uuid': 'iss-1',
        'title': 'SQL injection en endpoint',
        'description': 'La consulta concatena entrada del usuario…',
        'severity': 'critical',
        'label': 'Security',
        'status': 'open',
        'filePath': 'src/db/users.ts',
        'repository': {
          'full_name': 'org/kodus-ai',
          'name': 'kodus-ai',
        },
        'createdAt': '2026-12-10T10:00:00.000Z',
      });

      expect(issue.id, 'iss-1');
      expect(issue.title, 'SQL injection en endpoint');
      expect(issue.normalizedSeverity, 'critical');
      expect(issue.repository, 'org/kodus-ai');
      expect(issue.filePath, 'src/db/users.ts');
      expect(issue.createdAt, DateTime.utc(2026, 12, 10, 10));
    });

    test('payload vacío no lanza y usa valores por defecto', () {
      final issue = Issue.fromJson({});
      expect(issue.id, 'unknown');
      expect(issue.title, 'Sin título');
      expect(issue.normalizedSeverity, 'medium');
    });
  });

  group('CockpitValidation.fromJson (parseo tolerante)', () {
    test('mapea CockpitValidation con hasData y contador', () {
      final v = CockpitValidation.fromJson({
        'hasData': true,
        'pullRequestsCount': 42,
      });
      expect(v.hasData, isTrue);
      expect(v.pullRequestsCount, 42);
    });

    test('hasData como string y contador ausente', () {
      final v = CockpitValidation.fromJson({'hasData': 'false'});
      expect(v.hasData, isFalse);
      expect(v.pullRequestsCount, isNull);
    });
  });

  group('UsageOverview.fromJson (parseo tolerante)', () {
    test('mapea el shape de UsageOverviewReportContract', () {
      final usage = UsageOverview.fromJson({
        'totals': {'total': 150000},
        'totalCost': {'total': 3.75},
        'daily': [
          {'date': '2026-12-10', 'total': 50000},
          {'date': '2026-12-11', 'total': 100000},
        ],
        'byModel': [
          {
            'model': 'gpt-5',
            'total': 150000,
            'cost': {'total': 3.75},
          },
        ],
      });

      expect(usage.totalTokens, 150000);
      expect(usage.totalCost, 3.75);
      expect(usage.daily, hasLength(2));
      expect(usage.daily.last.tokens, 100000);
      expect(usage.byModel.single.model, 'gpt-5');
      expect(usage.byModel.single.cost, 3.75);
      expect(usage.isEmpty, isFalse);
    });

    test('payload vacío no lanza y queda vacío', () {
      final usage = UsageOverview.fromJson({});
      expect(usage.isEmpty, isTrue);
      expect(usage.totalTokens, 0);
    });
  });

  group('deep-link de notificaciones', () {
    test('PullRequestRef.toUri apunta a /pull-requests/detail con query', () {
      final uri = PullRequestRef(
        id: 'abc-1',
        number: 42,
        title: 'feat: detalle',
        repository: 'kodus-ai',
        state: 'open',
        url: 'https://github.com/kodustech/kodus-ai/pull/42',
      ).toUri();

      expect(uri.path, '/pull-requests/detail');
      expect(uri.queryParameters['id'], 'abc-1');
      expect(uri.queryParameters['number'], '42');
      expect(uri.queryParameters['state'], 'open');
      expect(uri.queryParameters['url'], contains('github.com'));

      // Y el round-trip desde query params reconstruye la referencia.
      final rebuilt = PullRequestRef.fromQuery(uri.queryParameters);
      expect(rebuilt.id, 'abc-1');
      expect(rebuilt.number, 42);
      expect(rebuilt.title, 'feat: detalle');
    });

    test('payloadToDetailUri reconstruye la URI desde el JSON del payload', () {
      final uri = NotificationService.payloadToDetailUri(
        '{"id":"abc-1","number":42,"title":"feat: detalle",'
        '"repository":"kodus-ai","state":"open",'
        '"url":"https://github.com/kodustech/kodus-ai/pull/42"}',
      );
      expect(uri, isNotNull);
      expect(uri!.path, '/pull-requests/detail');
      expect(uri.queryParameters['id'], 'abc-1');
      expect(uri.queryParameters['state'], 'open');
      expect(uri.queryParameters['url'], contains('github.com'));
    });

    test('payloadToDetailUri devuelve null con JSON inválido', () {
      expect(NotificationService.payloadToDetailUri('no-json'), isNull);
    });
  });

  group('Suggestion.fromJson (parseo tolerante)', () {
    test('mapea el shape del DTO real', () {
      final s = Suggestion.fromJson({
        'id': 'sug-1',
        'oneSentenceSummary': 'Extrae la validación a un helper',
        'suggestionContent': 'Considera extraer…',
        'severity': 'HIGH',
        'label': 'Mantenibilidad',
        'filePath': 'lib/main.dart',
        'relevantLinesStart': 12,
      });

      expect(s.id, 'sug-1');
      expect(s.summary, 'Extrae la validación a un helper');
      expect(s.normalizedSeverity, 'high');
      expect(s.locationLabel, 'lib/main.dart:12');
    });

    test('sin filePath → nivel PR; con payload vacío no lanza', () {
      final empty = Suggestion.fromJson({});
      expect(empty.locationLabel, 'nivel PR');
      expect(empty.normalizedSeverity, 'medium');
    });
  });

  group('KodusApiClient.normalizeBaseUrl', () {
    test('antepone https:// si falta el esquema y quita la barra final', () {
      expect(
        KodusApiClient.normalizeBaseUrl(' kodus.midominio.com '),
        'https://kodus.midominio.com',
      );
      expect(
        KodusApiClient.normalizeBaseUrl('https://kodus.midominio.com/'),
        'https://kodus.midominio.com',
      );
    });

    test('acepta https://', () {
      expect(
        KodusApiClient.normalizeBaseUrl('https://kodus.midominio.com'),
        'https://kodus.midominio.com',
      );
    });

    test('rechaza http:// en hosts públicos (token en claro)', () {
      expect(
        () => KodusApiClient.normalizeBaseUrl('http://kodus.midominio.com'),
        throwsArgumentError,
      );
      expect(
        () => KodusApiClient.normalizeBaseUrl('ftp://kodus.midominio.com'),
        throwsArgumentError,
      );
    });

    test('permite http:// solo en localhost o red privada (LAN self-hosted)', () {
      expect(
        KodusApiClient.normalizeBaseUrl('http://localhost:3000'),
        'http://localhost:3000',
      );
      expect(
        KodusApiClient.normalizeBaseUrl('http://127.0.0.1:8080'),
        'http://127.0.0.1:8080',
      );
      expect(
        KodusApiClient.normalizeBaseUrl('http://192.168.1.50'),
        'http://192.168.1.50',
      );
      expect(
        KodusApiClient.normalizeBaseUrl('http://10.0.0.7'),
        'http://10.0.0.7',
      );
      expect(
        KodusApiClient.normalizeBaseUrl('http://172.16.4.4'),
        'http://172.16.4.4',
      );
      expect(
        () => KodusApiClient.normalizeBaseUrl('http://172.33.1.1'),
        throwsArgumentError,
      );
    });

    test('hostnames con prefijo de rango privado NO son red privada', () {
      // review Kody PR #3: '10.evil.com' es un host público aunque empiece
      // por '10.' — exigir https para no filtrar el token en claro.
      expect(
        () => KodusApiClient.normalizeBaseUrl('http://10.evil.com'),
        throwsArgumentError,
      );
      expect(
        () => KodusApiClient.normalizeBaseUrl('http://192.168.evil.com'),
        throwsArgumentError,
      );
      expect(
        () => KodusApiClient.normalizeBaseUrl('http://172.16.5.evil.com'),
        throwsArgumentError,
      );
      // IPv4 con octeto inválido tampoco es un literal privado válido.
      expect(
        () => KodusApiClient.normalizeBaseUrl('http://300.168.1.1'),
        throwsArgumentError,
      );
    });
  });

  group('detectChanges (notificaciones de PRs)', () {
    final pr1Open = PullRequest(
      id: '1',
      title: 'PR uno',
      repository: 'kodus-ai',
      state: 'open',
      number: 1,
    );
    final pr1Merged = PullRequest(
      id: '1',
      title: 'PR uno',
      repository: 'kodus-ai',
      state: 'merged',
      number: 1,
    );
    final pr2 = PullRequest(
      id: '2',
      title: 'PR dos',
      repository: 'otro-repo',
      state: 'open',
      number: 2,
    );

    test('detecta PR nuevo cuando no está en el snapshot', () {
      final changes = detectChanges([pr1Open], {});
      expect(changes, hasLength(1));
      expect(changes.single.type, PRChangeType.newPR);
      expect(changes.single.pr.id, '1');
    });

    test('detecta cambio de estado', () {
      final changes = detectChanges([pr1Merged], {'1': 'open'});
      expect(changes, hasLength(1));
      expect(changes.single.type, PRChangeType.stateChanged);
      expect(changes.single.previousState, 'open');
      expect(changes.single.pr.state, 'merged');
    });

    test('no notifica si nada cambió', () {
      final changes = detectChanges([pr1Open], {'1': 'open'});
      expect(changes, isEmpty);
    });

    test('ignora repos silenciados', () {
      final changes = detectChanges(
        [pr1Open, pr2],
        {},
        mutedRepos: {'kodus-ai'},
      );
      expect(changes, hasLength(1));
      expect(changes.single.pr.repository, 'otro-repo');
    });

    test('detecta mezcla de nuevos y cambios de estado', () {
      final changes = detectChanges([pr1Merged, pr2], {'1': 'open'});
      expect(changes, hasLength(2));
      expect(
        changes.map((c) => c.type),
        containsAll([PRChangeType.newPR, PRChangeType.stateChanged]),
      );
    });
  });

  group('mergeSnapshots (paginación y expulsión diferida)', () {
    test('los PRs actuales prevalecen; activos ausentes sin contador', () {
      final previous = [pr(id: '1', state: 'open'), pr(id: '3', state: 'open')];
      final current = [pr(id: '1', state: 'merged'), pr(id: '2', state: 'open')];

      final merged = mergeSnapshots(previous, current);
      expect(merged.prs, hasLength(3));
      expect(merged.prs.singleWhere((p) => p.id == '1').state, 'merged');
      expect(merged.prs.singleWhere((p) => p.id == '3').state, 'open');
      // PR activo ausente: conservado SIN contador (lo acota el límite 200).
      expect(merged.missCounts, isEmpty);
    });

    test('un PR terminal ausente se retiene y luego se expulsa', () {
      final terminalAbsent = [pr(id: '9', state: 'closed')];
      final other = [pr(id: '4', state: 'open')];

      // Primer sondeo ausente: retenido con contador 1.
      final first = mergeSnapshots(terminalAbsent, other);
      expect(first.prs.map((p) => p.id), containsAll(['9', '4']));
      expect(first.missCounts, {'9': 1});

      // Y al reingresar como open dentro del periodo: stateChanged, no newPR.
      final reopened = [pr(id: '9', state: 'open')];
      final changes = detectChanges(reopened, statesMap(first.prs));
      expect(changes.single.type, PRChangeType.stateChanged);

      // Tras kEvictionMisses ausencias: expulsado.
      final evicted = mergeSnapshots(
        terminalAbsent,
        other,
        missCounts: {'9': kEvictionMisses - 1},
      );
      expect(evicted.prs.map((p) => p.id), ['4']);
      expect(evicted.missCounts, isEmpty);
    });

    test('un PR terminal presente resetea su contador de ausencias', () {
      final previous = [pr(id: '9', state: 'closed')];
      final current = [pr(id: '9', state: 'merged')];

      final merged = mergeSnapshots(previous, current, missCounts: {'9': 2});
      expect(merged.prs.map((p) => p.id), ['9']);
      expect(merged.missCounts, isEmpty);
    });
  });

  group('notificationIdFor (ids estables)', () {
    test('genera ids estables y distintos por PR, nunca 0', () {
      final a1 = NotificationService.notificationIdFor('pr-abc');
      final a2 = NotificationService.notificationIdFor('pr-abc');
      final b = NotificationService.notificationIdFor('pr-xyz');

      expect(a1, a2);
      expect(a1, isNot(equals(b)));
      expect(a1, isNot(equals(0)));
      expect(b, isNot(equals(0)));
    });
  });

  group('PullRequest.fromJson (parseo tolerante)', () {
    test('extrae repositoryId del objeto repo o del campo plano', () {
      final fromRepoObj = PullRequest.fromJson({
        'id': 'a',
        'repository': {'id': 'repo-uuid-1', 'name': 'kodus-ai'},
      });
      expect(fromRepoObj.repositoryId, 'repo-uuid-1');

      final fromFlat = PullRequest.fromJson({
        'id': 'b',
        'repositoryId': 'repo-uuid-2',
      });
      expect(fromFlat.repositoryId, 'repo-uuid-2');
    });

    test('mapea campos estándar', () {
      final pr = PullRequest.fromJson({
        'id': 'abc-123',
        'number': 42,
        'title': 'feat: nueva app',
        'repository': {'name': 'kodus-ai'},
        'state': 'open',
        'author': 'eztornado',
        'updatedAt': '2026-12-10T10:00:00.000Z',
      });

      expect(pr.id, 'abc-123');
      expect(pr.number, 42);
      expect(pr.title, 'feat: nueva app');
      expect(pr.repository, 'kodus-ai');
      expect(pr.state, 'open');
      expect(pr.author, 'eztornado');
      expect(pr.updatedAt, DateTime.utc(2026, 12, 10, 10));
    });

    test('tolera variantes de nombres de campo', () {
      final pr = PullRequest.fromJson({
        'pullNumber': '7',
        'pullRequestTitle': 'fix: bug',
        'repo': 'otro-repo',
        'status': 'merged',
      });

      expect(pr.number, 7);
      expect(pr.title, 'fix: bug');
      expect(pr.repository, 'otro-repo');
      expect(pr.state, 'merged');
    });

    test('nunca lanza con payload vacío', () {
      final pr = PullRequest.fromJson({});
      expect(pr.id, 'unknown');
      expect(pr.title, '');
      expect(pr.state, 'unknown');
    });
  });

  group('PRs: executions 2.2.13 (doble data + teamId)', () {
    final executionItem = <String, dynamic>{
      'prId': 'exec-1',
      'prNumber': 13,
      'title': 'Brain 2.0',
      'status': 'open',
      'merged': false,
      'repositoryName': 'EZMusicProduction',
      'repositoryId': 'repo-1',
      'author': {'id': '65394541', 'username': 'eztornado', 'name': ''},
      'openedAt': '2026-12-01T10:00:00.000Z',
      'updatedAt': '2026-12-12T13:38:51.203Z',
      'url': 'https://github.com/eztornado/EZMusicProduction/pull/13',
      'headBranchRef': 'eztornado/depuracion-conexion-api-selfhosted',
      'reviewMode': 'balanced',
      'suggestionsCount': {
        'sent': 7,
        'filtered': 0,
        'failed': 0,
        'replaced': 0,
        'unresolved': 1,
        'unresolvedBySeverity': {
          'critical': 0,
          'high': 1,
          'medium': 0,
          'low': 0,
        },
      },
      'codeReviewTimeline': [
        {
          'uuid': 't1',
          'status': 'success',
          'stageLabel': 'Kody Review Started',
          'createdAt': '2026-12-12T13:36:32.404Z',
          'finishedAt': null,
          'metadata': {'visibility': 'primary'},
        },
        {
          'uuid': 't2',
          'status': 'success',
          'stageLabel': 'Agent-Based Code Review',
          'createdAt': '2026-12-12T13:36:37.260Z',
          'finishedAt': '2026-12-12T13:38:40.906Z',
          'metadata': {'visibility': 'secondary'},
        },
      ],
      'automationExecution': {'status': 'success', 'errorMessage': null},
    };

    test('PullRequest.fromJson mapea el shape de execution 2.2.13', () {
      final pr = PullRequest.fromJson(executionItem);
      expect(pr.id, 'exec-1');
      expect(pr.number, 13);
      expect(pr.title, 'Brain 2.0');
      expect(pr.state, 'open');
      expect(pr.repository, 'EZMusicProduction');
      expect(pr.repositoryId, 'repo-1');
      expect(pr.author, 'eztornado');
      expect(pr.url, contains('/pull/13'));
      expect(pr.updatedAt, DateTime.utc(2026, 12, 12, 13, 38, 51, 203));
      expect(pr.suggestionsSent, 7);
      expect(pr.suggestionsUnresolved, 1);
      expect(pr.reviewsCount, 2);
      expect(pr.reviewMode, 'balanced');
      expect(pr.headBranchRef, 'eztornado/depuracion-conexion-api-selfhosted');
      expect(pr.openedAt, DateTime.utc(2026, 12, 1, 10));
      expect(pr.runStatus, 'success');
      expect(pr.reviewTimeline, hasLength(2));
      expect(pr.reviewTimeline.first.stageLabel, 'Kody Review Started');
      expect(pr.reviewTimeline.first.visibility, 'primary');
      expect(pr.reviewTimeline.last.stageLabel, 'Agent-Based Code Review');
      expect(pr.reviewTimeline.last.visibility, 'secondary');
      expect(
        pr.reviewTimeline.last.finishedAt,
        DateTime.utc(2026, 12, 12, 13, 38, 40, 906),
      );
    });

    test('merged=true → merged; closedAt → closed', () {
      expect(
        PullRequest.fromJson({...executionItem, 'merged': true}).state,
        'merged',
      );
      expect(
        PullRequest.fromJson({
          ...executionItem,
          'closedAt': '2026-12-10T00:00:00.000Z',
        }).state,
        'closed',
      );
    });

    test('fetchPullRequests consulta por teamId y parsea el doble data',
        () async {
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        token: 'tok',
        dio: Dio()
          ..httpClientAdapter = _RouteAdapter({
            '/team/': ResponseBody.fromString(
              jsonEncode({
                'data': [
                  {'uuid': 'team-1', 'name': 'Admin - team'},
                ],
              }),
              200,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
              },
            ),
            '/pull-requests/executions': ResponseBody.fromString(
              jsonEncode({
                'data': {
                  'data': [executionItem],
                  'pagination': {'totalItems': 1},
                },
              }),
              200,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
              },
            ),
          }),
      );
      final prs = await client.fetchPullRequests();
      expect(prs, hasLength(1));
      expect(prs.single.id, 'exec-1');
      expect(prs.single.repository, 'EZMusicProduction');
    });

    test('fetchPullRequests sin equipos hace la query simple', () async {
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        token: 'tok',
        dio: Dio()
          ..httpClientAdapter = _RouteAdapter({
            '/team/': ResponseBody.fromString(
              jsonEncode({'data': []}),
              200,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
              },
            ),
            '/pull-requests/executions': ResponseBody.fromString(
              jsonEncode({
                'data': [
                  {'id': 'legacy-1', 'title': 'PR legacy', 'state': 'open'},
                ],
              }),
              200,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
              },
            ),
          }),
      );
      final prs = await client.fetchPullRequests();
      expect(prs, hasLength(1));
      expect(prs.single.id, 'legacy-1');
    });

    test('el status del run de review no se usa como estado del PR', () {
      // review Kody PR #25: 'status' en executions es el estado del run
      // (success/failed…), no del PR → no debe mapearse a state.
      final pr = PullRequest.fromJson({...executionItem, 'status': 'success'});
      expect(pr.state, 'unknown');
      expect(
        PullRequest.fromJson({
          ...executionItem,
          'state': 'open',
          'status': 'success',
        }).state,
        'open',
      );
    });

    test('un equipo que falla no rompe el resto de equipos', () async {
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        token: 'tok',
        dio: Dio()
          ..httpClientAdapter = _FnAdapter((options) {
            if (options.uri.path == '/team/') {
              return ResponseBody.fromString(
                jsonEncode({
                  'data': [
                    {'uuid': 'team-roto', 'name': 'Roto'},
                    {'uuid': 'team-bueno', 'name': 'Bueno'},
                  ],
                }),
                200,
                headers: {
                  Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            if (options.queryParameters['teamId'] == 'team-roto') {
              return ResponseBody.fromString(
                jsonEncode({'message': 'boom'}),
                500,
                headers: {
                  Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            return ResponseBody.fromString(
              jsonEncode({
                'data': {
                  'data': [
                    {...executionItem, 'prId': 'exec-2'},
                  ],
                },
              }),
              200,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
              },
            );
          }),
      );
      final prs = await client.fetchPullRequests();
      expect(prs.map((p) => p.id), contains('exec-2'));
    });

    test('deduplica PRs cuando el API ignora teamId', () async {
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        token: 'tok',
        dio: Dio()
          ..httpClientAdapter = _FnAdapter((options) {
            if (options.uri.path == '/team/') {
              return ResponseBody.fromString(
                jsonEncode({
                  'data': [
                    {'uuid': 't1', 'name': 'A'},
                    {'uuid': 't2', 'name': 'B'},
                  ],
                }),
                200,
                headers: {
                  Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            return ResponseBody.fromString(
              jsonEncode({
                'data': {
                  'data': [executionItem],
                  'pagination': {'totalItems': 1},
                },
              }),
              200,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
              },
            );
          }),
      );
      final prs = await client.fetchPullRequests();
      expect(prs, hasLength(1));
    });

    test('omite equipos con id unknown y usa la query simple', () async {
      var simpleQueryUsed = false;
      final client = KodusApiClient(
        baseUrl: 'https://kodus.local',
        token: 'tok',
        dio: Dio()
          ..httpClientAdapter = _FnAdapter((options) {
            if (options.uri.path == '/team/') {
              return ResponseBody.fromString(
                jsonEncode({
                  'data': [
                    {'uuid': 'unknown', 'name': 'Fantasma'},
                  ],
                }),
                200,
                headers: {
                  Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            if (options.uri.path == '/pull-requests/executions') {
              simpleQueryUsed = !options.queryParameters.containsKey('teamId');
            }
            return ResponseBody.fromString(
              jsonEncode({
                'data': [
                  {'id': 'legacy-2', 'title': 'Legacy', 'state': 'open'},
                ],
              }),
              200,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
              },
            );
          }),
      );
      final prs = await client.fetchPullRequests();
      expect(prs.single.id, 'legacy-2');
      expect(simpleQueryUsed, isTrue);
    });
  });

  group('detectChanges: estado de revisión de Kody (runStatus)', () {
    final executionItem = <String, dynamic>{
      'prId': 'exec-rs',
      'prNumber': 13,
      'title': 'Brain 2.0',
      'status': 'open',
      'merged': false,
      'repositoryName': 'EZMusicProduction',
      'author': {'id': '65394541', 'username': 'eztornado', 'name': ''},
      'openedAt': '2026-12-01T10:00:00.000Z',
      'updatedAt': '2026-12-12T13:38:51.203Z',
      'url': 'https://github.com/eztornado/EZMusicProduction/pull/13',
      'codeReviewTimeline': [
        {'uuid': 't1', 'status': 'success'},
      ],
    };
    final prInProgress = PullRequest.fromJson({
      ...executionItem,
      'prId': 'exec-rs-progress',
      'automationExecution': {'status': 'in progress'},
    });
    final prSuccess = PullRequest.fromJson({
      ...executionItem,
      'prId': 'exec-rs-success',
      'automationExecution': {'status': 'success'},
    });

    test('in progress → success notifica reviewStatusChanged', () {
      final changes = detectChanges(
        [prSuccess],
        {prSuccess.id: 'open'},
        previousRunStatuses: {prSuccess.id: 'in progress'},
      );
      expect(changes, hasLength(1));
      expect(changes.single.type, PRChangeType.reviewStatusChanged);
      expect(changes.single.title, contains('terminó la revisión'));
      expect(changes.single.previousRunStatus, 'in progress');
    });

    test('entrada a "in progress" notifica que Kody está revisando', () {
      final changes = detectChanges(
        [prInProgress],
        {prInProgress.id: 'open'},
        previousRunStatuses: {prInProgress.id: 'success'},
      );
      expect(changes.single.type, PRChangeType.reviewStatusChanged);
      expect(changes.single.title, contains('está revisando'));
    });

    test('primer sondeo sin runStatus previo no notifica revisión', () {
      final changes = detectChanges(
        [prInProgress],
        {prInProgress.id: 'open'},
      );
      expect(
        changes.where((c) => c.type == PRChangeType.reviewStatusChanged),
        isEmpty,
      );
    });

    test('mismo runStatus no notifica', () {
      final changes = detectChanges(
        [prSuccess],
        {prSuccess.id: 'open'},
        previousRunStatuses: {prSuccess.id: 'success'},
      );
      expect(
        changes.where((c) => c.type == PRChangeType.reviewStatusChanged),
        isEmpty,
      );
    });

    test('runStatusesMap registra solo PRs con runStatus', () {
      final map = runStatusesMap([prSuccess, prInProgress]);
      expect(map, hasLength(2));
      expect(map[prSuccess.id], 'success');
    });
  });

  group('SessionController', () {
    late Map<String, String> written;
    late CredentialsStore store;

    setUp(() {
      written = <String, String>{};
      store = CredentialsStore(
        storage: FakeSecureStorage(written),
      );
    });

    test('signIn guarda credenciales y autentica', () async {
      final controller = SessionController(store);
      expect(controller.state.isAuthenticated, isFalse);

      await controller.signIn(baseUrl: 'https://kodus.local', token: 'tok');
      expect(controller.state.isAuthenticated, isTrue);
      expect(controller.state.baseUrl, 'https://kodus.local');
      expect(written['kodus.baseUrl'], 'https://kodus.local');
      expect(written['kodus.token'], 'tok');
    });

    test('signOut borra credenciales', () async {
      final controller = SessionController(store);
      await controller.signIn(baseUrl: 'https://kodus.local', token: 'tok');
      await controller.signOut();

      expect(controller.state.isAuthenticated, isFalse);
      expect(written, isNot(contains('kodus.token')));
    });
  });
}

/// Adaptador que responde con HTML (simula que la URL apunta a la web
/// en vez de a la API — bug de la v1.0.0).
class _HtmlAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      '<!DOCTYPE html><html><body>SPA</body></html>',
      200,
      headers: {
        Headers.contentTypeHeader: ['text/html; charset=utf-8'],
      },
    );
  }
}

/// Adaptador que enruta por path (para probar flujos con varias llamadas:
/// /team/ + /pull-requests/executions, etc.).
class _RouteAdapter implements HttpClientAdapter {
  _RouteAdapter(this.routes);

  final Map<String, ResponseBody> routes;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final match = routes[options.uri.path];
    if (match != null) return match;
    return ResponseBody.fromString(
      jsonEncode({'message': 'Not Found'}),
      404,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }
}

/// Adaptador con handler programable (permite distinguir por query params).
class _FnAdapter implements HttpClientAdapter {
  _FnAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => handler(options);
}

/// Adaptador que devuelve un objeto JSON con el estado indicado (para
/// probar POST /auth/login: 200 con accessToken y 401 con credenciales
/// inválidas).
class _JsonMapAdapter implements HttpClientAdapter {
  _JsonMapAdapter(this.payload, [this.status = 200]);

  final Map<String, dynamic> payload;
  final int status;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(payload),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }
}

/// Adaptador que devuelve un cuerpo String (JSON pelado del
/// ApiStringResponseDto de `/organization/name`, o text/plain para
/// probar la tolerancia de fetchOrganizationName — review Kody PR #20).
class _JsonStringAdapter implements HttpClientAdapter {
  _JsonStringAdapter(
    this.value, [
    this.contentType = 'application/json; charset=utf-8',
  ]);

  final String value;
  final String contentType;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    // JSON solo si el content-type lo es; en text/plain el cuerpo va tal
    // cual (dio no lo descodificará y fetchOrganizationName lo devuelve
    // como string pelado — review Kody PR #20).
    final body = contentType.contains('json') ? jsonEncode(value) : value;
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [contentType],
      },
    );
  }
}

/// Servidor HTTP local para ejercitar `probeApiBase` con respuestas reales
/// (redirecciones incluidas).
Future<HttpServer> _startServer(
  Future<void> Function(HttpRequest request) handler,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) => handler(request));
  return server;
}

class FakeSecureStorage extends FlutterSecureStorage {
  FakeSecureStorage(this.backing);

  final Map<String, String> backing;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => backing[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      backing.remove(key);
    } else {
      backing[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => backing.remove(key);
}
