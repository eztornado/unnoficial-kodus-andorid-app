import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'app/app.dart';
import 'app/router.dart';
import 'core/storage/session_controller.dart';
import 'notifications/background_poll.dart';
import 'notifications/notification_settings.dart';
import 'notifications/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final container = ProviderContainer();
  // Carga la sesión guardada (URL de la instancia self-hosted + token) antes
  // del primer frame para que el router pueda redirigir correctamente.
  await container.read(sessionProvider.notifier).restore();

  // Notificaciones nativas: canal + permisos se piden desde Ajustes;
  // aquí solo preparamos WorkManager y el plugin de notificaciones.
  try {
    await Workmanager().initialize(callbackDispatcher);
    await NotificationService.instance.initialize();
    // Deep-link: tocar una notificación abre el detalle del PR.
    NotificationService.onNotificationTap = (payload) {
      final uri = NotificationService.payloadToDetailUri(payload);
      if (uri != null) container.read(routerProvider).go(uri.toString());
    };
  } catch (_) {
    // Plataformas sin soporte de plugins nativos (tests, escritorio…).
  }

  // Sondeo en primer plano: WorkManager no baja de 15 minutos en
  // background, asi que con intervalos menores la app ya sondea por su
  // cuenta mientras esta abierta. Lee los ajustes en cada tick: cambiar el
  // intervalo o desactivar notificaciones aplica sin reiniciar.
  var ultimoSondeo = DateTime.now().subtract(const Duration(hours: 1));
  Timer.periodic(const Duration(minutes: 1), (_) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final settings = await NotificationSettingsStore(prefs).load();
      if (!settings.enabled || settings.intervalMinutes >= 15) return;
      if (DateTime.now().difference(ultimoSondeo) <
          Duration(minutes: settings.intervalMinutes)) {
        return;
      }
      // Solo sondea con la app visible: en background cubre WorkManager
      // (minimo 15 min) y evitar notificaciones con la UI oculta.
      final lifecycleState = WidgetsBinding.instance.lifecycleState;
      if (lifecycleState == AppLifecycleState.paused ||
          lifecycleState == AppLifecycleState.detached) {
        return;
      }
      ultimoSondeo = DateTime.now();
      await pollAndNotify();
    } catch (_) {
      // Sin preferencias disponibles (tests, escritorio): nada que hacer.
    }
  });

  runApp(
    UncontrolledProviderScope(container: container, child: const KodusApp()),
  );

  // Arranque en frío: la app se abrió tocando una notificación.
  try {
    final payload = await NotificationService.instance.initialPayload();
    if (payload != null) {
      final uri = NotificationService.payloadToDetailUri(payload);
      if (uri != null) container.read(routerProvider).go(uri.toString());
    }
  } catch (_) {
    // Sin detalles de lanzamiento disponibles.
  }
}
