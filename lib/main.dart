import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workmanager/workmanager.dart';

import 'app/app.dart';
import 'app/router.dart';
import 'core/storage/session_controller.dart';
import 'notifications/background_poll.dart';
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
