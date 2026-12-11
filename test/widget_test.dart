import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kodus_mobile/core/api/kodus_api_client.dart';
import 'package:kodus_mobile/core/models/pull_request.dart';
import 'package:kodus_mobile/core/storage/credentials_store.dart';
import 'package:kodus_mobile/core/storage/session_controller.dart';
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

  group('mergeSnapshots (paginación y expulsión diferida)', () {
    test('los PRs actuales prevalecen y los ausentes se conservan 1 ciclo', () {
      final previous = [
        pr(id: '1', state: 'open'),
        pr(id: '3', state: 'open'),
      ];
      final current = [pr(id: '1', state: 'merged'), pr(id: '2', state: 'open')];

      final merged = mergeSnapshots(previous, current);
      expect(merged.prs, hasLength(3));
      expect(merged.prs.singleWhere((p) => p.id == '1').state, 'merged');
      expect(merged.prs.singleWhere((p) => p.id == '3').state, 'open');
      expect(merged.missCounts, {'3': 1});
    });

    test('expulsa un PR ausente tras N sondeos consecutivos', () {
      final previous = [pr(id: '3', state: 'open')];
      final current = [pr(id: '4', state: 'open')];

      // Ya lleva 2 ausencias (kEvictionMisses - 1): al 3º se expulsa.
      final merged = mergeSnapshots(previous, current, missCounts: {
        '3': kEvictionMisses - 1,
      });
      expect(merged.prs.map((p) => p.id), ['4']);
      expect(merged.missCounts, isEmpty);
    });

    test('un PR que reaparece resetea su contador de ausencias', () {
      final previous = [pr(id: '3', state: 'open')];
      final current = [pr(id: '3', state: 'open')];

      final merged = mergeSnapshots(previous, current, missCounts: {'3': 2});
      expect(merged.prs.map((p) => p.id), ['3']);
      expect(merged.missCounts, isEmpty);
    });

    test('un PR terminale ausente se conserva hasta agotar ausencias', () {
      // Reabierto tras closed dentro del periodo: debe seguir en snapshot
      // para notificar cambio de estado y no "nuevo PR".
      final previous = [pr(id: '9', state: 'closed')];
      final current = [pr(id: '4', state: 'open')];

      final merged = mergeSnapshots(previous, current);
      expect(merged.prs.map((p) => p.id), containsAll(['9', '4']));
      expect(merged.missCounts, {'9': 1});

      // Y al reingresar como open, detecta stateChanged (no newPR):
      final reopened = [pr(id: '9', state: 'open')];
      final changes = detectChanges(
        reopened,
        statesMap(merged.prs),
      );
      expect(changes.single.type, PRChangeType.stateChanged);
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
