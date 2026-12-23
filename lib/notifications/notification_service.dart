import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../core/models/pull_request.dart';
import '../features/prs/pull_request_detail_screen.dart';
import 'pr_changes.dart';

/// Envoltorio sobre `flutter_local_notifications`: inicialización, canal de
/// notificaciones, permisos y publicación agrupada de cambios de PRs.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const _channelId = 'kodus_prs';
  static const _channelName = 'Reviews';
  static const _groupId = 'kodus_prs_group';

  bool _initialized = false;

  /// Callback invocado al tocar una notificación (payload = JSON del PR).
  static void Function(String payload)? onNotificationTap;

  /// Inicializa el plugin y crea el canal de notificaciones (Android).
  Future<void> initialize() async {
    if (_initialized) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) {
          onNotificationTap?.call(payload);
        }
      },
    );

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: 'Nuevas reviews y cambios de estado revisados por Kody',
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
        payload: jsonEncode(_payloadFor(change.pr)),
      );
    }

    if (changes.length > 1) {
      final summaryBody = changes
          .take(5)
          .map((c) => '• ${c.title}')
          .join('\n');
      await _summary(
        'Kodus: ${changes.length} cambios en tus Reviews',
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

  /// JSON compacto con lo mínimo para abrir el detalle del PR.
  static Map<String, dynamic> _payloadFor(PullRequest pr) => {
    'id': pr.id,
    if (pr.number != null) 'number': pr.number,
    if (pr.title.isNotEmpty) 'title': pr.title,
    if (pr.repository.isNotEmpty) 'repository': pr.repository,
    if (pr.state != 'unknown') 'state': pr.state,
    if (pr.url != null && pr.url!.isNotEmpty) 'url': pr.url,
    if (pr.repositoryId != null && pr.repositoryId!.isNotEmpty)
      'repositoryId': pr.repositoryId,
  };

  /// Payload pendiente si la app arrancó tocando una notificación
  /// (arranque en frío); `null` si no.
  Future<String?> initialPayload() async {
    await initialize();
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details != null && details.didNotificationLaunchApp) {
      final response = details.notificationResponse;
      final payload = response?.payload;
      if (payload != null && payload.isNotEmpty) return payload;
    }
    return null;
  }

  /// Convierte un payload de notificación en una URI de detalle.
  static Uri? payloadToDetailUri(String payload) {
    try {
      final json = jsonDecode(payload);
      if (json is! Map<String, dynamic>) return null;
      return PullRequestRef(
        id: json['id']?.toString() ?? 'unknown',
        number: json['number'] is int
            ? json['number'] as int
            : int.tryParse(json['number']?.toString() ?? ''),
        title: json['title']?.toString() ?? '',
        repository: json['repository']?.toString() ?? '',
        state: json['state']?.toString() ?? 'unknown',
        url: json['url']?.toString(),
        repositoryId: json['repositoryId']?.toString(),
      ).toUri();
    } on FormatException {
      return null;
    }
  }

  Future<void> _show(int id, String title, String? body,
      {String? payload}) async {
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      payload: payload,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'Nuevas reviews y cambios de estado',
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
          channelDescription: 'Nuevas reviews y cambios de estado',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          groupKey: _groupId,
          setAsGroupSummary: true,
          styleInformation: InboxStyleInformation(
            [],
            summaryText: 'Cambios de Reviews',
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
