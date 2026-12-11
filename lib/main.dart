import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workmanager/workmanager.dart';

import 'app/app.dart';
import 'core/storage/session_controller.dart';
import 'notifications/background_poll.dart';
import 'notifications/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Notificaciones nativas: canal + permisos se piden desde Ajustes;
  // aquí solo preparamos WorkManager y el plugin de notificaciones.
  try {
    await Workmanager().initialize(callbackDispatcher);
    await NotificationService.instance.initialize();
  } catch (_) {
    // Plataformas sin soporte de plugins nativos (tests, escritorio…).
  }

  final container = ProviderContainer();
  // Carga la sesión guardada (URL de la instancia self-hosted + token) antes
  // del primer frame para que el router pueda redirigir correctamente.
  await container.read(sessionProvider.notifier).restore();

  runApp(
    UncontrolledProviderScope(container: container, child: const KodusApp()),
  );
}
