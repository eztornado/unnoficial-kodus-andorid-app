import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'pr_changes.dart';

/// Envoltorio sobre `flutter_local_notifications`: inicialización, canal de
/// notificaciones, permisos y publicación agrupada de cambios de PRs.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const _channelId = 'kodus_prs';
  static const _channelName = 'Pull Requests';
  static const _groupId = 'kodus_prs_group';

  bool _initialized = false;

  /// Inicializa el plugin y crea el canal de notificaciones (Android).
  Future<void> initialize() async {
    if (_initialized) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    );
    await _plugin.initialize(settings: settings);

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: 'Nuevos PRs y cambios de estado revisados por Kody',
          importance: Importance.defaultImportance,
        ),
      );
    }
    _initialized = true;
  }

  /// Pide permiso de notificaciones (Android 13+ / iOS).
  ///
  /// Devuelve `true` si el permiso quedó concedido.
  Future<bool> requestPermission() async {
    await initialize();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      final granted = await ios.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? true;
    }
    // Otras plataformas (tests/escritorio): sin permiso que pedir.
    return true;
  }

  /// Notifica los [changes] detectados. Si hay varios, los agrupa por
  /// repositorio y añade una notificación resumen estilo inbox (Android).
  Future<void> notifyChanges(List<PRChange> changes) async {
    if (changes.isEmpty) return;
    await initialize();

    for (final change in changes.take(10)) {
      await _show(
        notificationIdFor(change.pr.id),
        change.title,
        change.pr.title,
      );
    }

    if (changes.length > 1) {
      final summaryBody = changes
          .take(5)
          .map((c) => '• ${c.title}')
          .join('\n');
      await _summary(
        'Kodus: ${changes.length} cambios en tus PRs',
        summaryBody,
      );
    }
  }

  /// Id de notificación estable por PR (evita que cada sondeo sobrescriba
  /// las notificaciones anteriores; review Kody, PR #4). El id 0 queda
  /// reservado para la notificación resumen del grupo.
  static int notificationIdFor(String prId) {
    final hash = prId.hashCode & 0x7fffffff;
    return hash == 0 ? 1 : hash;
  }

  Future<void> _show(int id, String title, String? body) async {
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'Nuevos PRs y cambios de estado',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          groupKey: _groupId,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  /// Notificación resumen del grupo (colapsa las individuales en Android).
  Future<void> _summary(String title, String body) async {
    await _plugin.show(
      id: 0,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'Nuevos PRs y cambios de estado',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          groupKey: _groupId,
          setAsGroupSummary: true,
          styleInformation: InboxStyleInformation(
            [],
            summaryText: 'Cambios de Pull Requests',
          ),
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
        ),
      ),
    );
  }
}
