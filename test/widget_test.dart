import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kodus_mobile/core/api/kodus_api_client.dart';
import 'package:kodus_mobile/core/models/pull_request.dart';
import 'package:kodus_mobile/core/storage/credentials_store.dart';
import 'package:kodus_mobile/core/storage/session_controller.dart';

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
