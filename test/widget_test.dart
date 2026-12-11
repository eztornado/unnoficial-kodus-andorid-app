import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kodus_mobile/core/api/kodus_api_client.dart';
import 'package:kodus_mobile/core/models/pull_request.dart';
import 'package:kodus_mobile/core/storage/credentials_store.dart';
import 'package:kodus_mobile/core/storage/session_controller.dart';
import 'package:kodus_mobile/notifications/notification_service.dart';
import 'package:kodus_mobile/notifications/pr_changes.dart';

void main() {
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

  group('mergeSnapshots (paginación)', () {
    test('los PRs actuales prevalecen y se conservan los ausentes', () {
      final previous = [
        PullRequest(
          id: '1',
          title: 'PR uno',
          repository: 'kodus-ai',
          state: 'open',
          number: 1,
        ),
        PullRequest(
          id: '3',
          title: 'PR tres (página 2)',
          repository: 'kodus-ai',
          state: 'open',
          number: 3,
        ),
      ];
      final current = [
        PullRequest(
          id: '1',
          title: 'PR uno',
          repository: 'kodus-ai',
          state: 'merged',
          number: 1,
        ),
        PullRequest(
          id: '2',
          title: 'PR dos',
          repository: 'otro-repo',
          state: 'open',
          number: 2,
        ),
      ];

      final merged = mergeSnapshots(previous, current);
      expect(merged, hasLength(3));
      expect(merged.singleWhere((p) => p.id == '1').state, 'merged');
      expect(merged.singleWhere((p) => p.id == '3').state, 'open');
      expect(merged.singleWhere((p) => p.id == '2').repository, 'otro-repo');
    });

    test('descarta los PRs ausentes en estado terminal (closed/merged)', () {
      final previous = [
        PullRequest(
          id: '1',
          title: 'PR mergeado ausente',
          repository: 'kodus-ai',
          state: 'merged',
          number: 1,
        ),
        PullRequest(
          id: '2',
          title: 'PR cerrado ausente',
          repository: 'kodus-ai',
          state: 'closed',
          number: 2,
        ),
        PullRequest(
          id: '3',
          title: 'PR abierto ausente',
          repository: 'kodus-ai',
          state: 'open',
          number: 3,
        ),
      ];
      final current = [
        PullRequest(
          id: '4',
          title: 'PR nuevo',
          repository: 'otro-repo',
          state: 'open',
          number: 4,
        ),
      ];

      final merged = mergeSnapshots(previous, current);
      // El PR abierto ausente se conserva; los terminales se descartan.
      expect(merged, hasLength(2));
      expect(merged.map((p) => p.id), containsAll(['3', '4']));
      expect(merged.map((p) => p.id), isNot(contains('1')));
      expect(merged.map((p) => p.id), isNot(contains('2')));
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
