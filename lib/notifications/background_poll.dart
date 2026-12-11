import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../core/api/kodus_api_client.dart';
import '../core/storage/credentials_store.dart';
import 'notification_service.dart';
import 'notification_settings.dart';
import 'pr_changes.dart';
import 'pr_snapshot_store.dart';

/// Nombre del callback registrado en WorkManager (también identificador de
/// BGTaskScheduler en iOS; debe coincidir con Info.plist).
const kPollTaskName = 'dev.eztornado.kodus_mobile.prPoll';

/// `uniqueName` del trabajo periódico en Android.
const kPollUniqueName = 'kodus.prPoll.periodic';

/// Dispatcher raíz de WorkManager. Se ejecuta en un isolate de fondo, sin el
/// `ProviderContainer` de la UI: reconstruye sus dependencias aquí.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await pollAndNotify();
      return true;
    } catch (_) {
      // Devolver false hace que WorkManager reintente con backoff.
      return false;
    }
  });
}

/// Sondea la API de la instancia, difiere contra el último snapshot y
/// notifica los cambios detectados.
///
/// No lanza: cualquier error se registra y se devuelve `false` para que el
/// planificador reintente.
Future<bool> pollAndNotify() async {
  try {
    final prefs = await SharedPreferences.getInstance();

    final settings = await NotificationSettingsStore(prefs).load();
    if (!settings.enabled) return true;

    final creds = CredentialsStore();
    final baseUrl = await creds.readBaseUrl();
    final token = await creds.readToken();
    if (baseUrl == null || token == null) return true;
    // Usa la URL de la API detectada en onboarding (puede diferir de la web).
    final apiBaseUrl = await creds.readApiBaseUrl();
    final api = KodusApiClient(
      baseUrl: apiBaseUrl ?? baseUrl,
      token: token,
    );
    final prs = await api.fetchPullRequests();

    final store = PRSnapshotStore(prefs);
    final previous = await store.loadAll();
    final missCounts = await store.loadMissCounts();
    final merged = mergeSnapshots(previous, prs, missCounts: missCounts);
    final changes = detectChanges(
      prs,
      statesMap(previous),
      mutedRepos: settings.mutedRepos,
    );

    // Notifica ANTES de persistir: si la publicación falla, el snapshot
    // queda intacto y el próximo sondeo reintentará el evento
    // (review Kody, PR #4 — no perder cambios de PR).
    if (changes.isNotEmpty) {
      await NotificationService.instance.notifyChanges(changes);
    }

    await store.saveAll(prs: merged.prs, missCounts: merged.missCounts);
    return true;
  } catch (_) {
    return false;
  }
}

/// Programa el sondeo periódico con la frecuencia indicada (mínimo 15 min).
///
/// En Android usa WorkManager; en iOS BGTaskScheduler (no garantiza el
/// intervalo exacto: iOS decide según el patrón de uso del usuario).
Future<void> schedulePolling(Duration frequency) async {
  await Workmanager().registerPeriodicTask(
    kPollUniqueName,
    kPollTaskName,
    frequency: frequency,
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    constraints: Constraints(networkType: NetworkType.connected),
  );
}

/// Cancela el sondeo periódico.
Future<void> cancelPolling() =>
    Workmanager().cancelByUniqueName(kPollUniqueName);

/// Comprueba ahora si hay cambios (acceso manual desde Ajustes).
Future<bool> checkNow() => pollAndNotify();
