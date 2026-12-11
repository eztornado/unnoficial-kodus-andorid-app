# HITO 1 — Especificación técnica

> Issue de seguimiento: [#1](https://github.com/eztornado/unnoficial-kodus-andorid-app/issues/1)

Este documento recoge la especificación técnica del primer hito de desarrollo de la app móvil no oficial de Kodus.

## 1. Resumen

Desarrollar una app Flutter (Android primero, iOS después) que actúe como cliente del panel web de Kodus contra instancias **self-hosted**, con paridad funcional y notificaciones nativas para actividad de Pull Requests.

## 2. Stack propuesto

| Área | Elección | Notas |
|------|----------|-------|
| Framework | Flutter ≥ 3.x, Dart | Objetivo principal Android; estructura lista para iOS |
| Estado | Riverpod o Bloc | A decidir en el scaffold |
| Almacenamiento seguro | `flutter_secure_storage` | Tokens en Keystore/Keychain |
| HTTP | `dio` | Interceptores de auth, retry y logging |
| Notificaciones | `flutter_local_notifications` + `workmanager` (Android) / `BGTaskScheduler` (iOS) | Polling en background |
| Navegación | `go_router` | Deep-links desde notificaciones |

## 3. Conexión a instancia self-hosted

1. **Onboarding**: el usuario introduce la URL base (ej. `https://kodus.midominio.com`) y valida conectividad contra la API (`apps/api` de kodus-ai).
2. **Autenticación**: login con credenciales o API key/token; el token se guarda cifrado y se refresca según lo soporte la API.
3. **Certificados**: opción explícita para aceptar certificados autofirmados, **anclada al certificado concreto del usuario** (fingerprint SPKI/SHA-256 o clave pública, no aceptación genérica de `badCertificateCallback`), aplicada únicamente al origen self-hosted configurado y **nunca a Kodus Cloud**. Tras el review de Kody (PR #2), se descarta aceptar cualquier certificado por el riesgo MITM.
4. **Multi-entorno**: posibilidad de alternar entre self-hosted y Kodus Cloud.

## 4. Paridad con el panel web

Secciones detectadas en `apps/web/src/app/(app)` de kodus-ai que la app debe cubrir:

| Sección web | Prioridad en HITO 1 |
|-------------|---------------------|
| Cockpit | Alta (lectura) |
| Pull Requests | Alta (completa) |
| Review Suggestions | Media |
| Issues | Media (lectura) |
| Library | Baja |
| Deep Scan | Baja |
| BYOK | Media |
| Token Usage | Media (lectura) |
| Organization | Baja |
| Settings | Media |
| User Logs / Runtime | Baja (lectura) |

En HITO 1 se exige: conexión + PRs completos + notificaciones. El resto puede entregarse en modo lectura y completarse en hitos posteriores.

## 5. Notificaciones nativas

Dado que una instancia self-hosted no suele ofrecer push, la estrategia implementada es **polling**:

- `WorkManager` (Android) / `BGTaskScheduler` (iOS) consulta la API cada N minutos (15/30/60/240, configurable en Ajustes).
- Diff del estado de PRs (`lib/notifications/pr_changes.dart`) contra la última instantánea persistida en `shared_preferences` (`PRSnapshotStore`).
- Se notifica cuando: (a) aparece un PR nuevo en un repositorio vigilado, (b) un PR vigilado cambia de estado.
- Notificaciones agrupadas con resumen estilo inbox en Android (canal `kodus_prs`), vía `flutter_local_notifications`.
- Permisos: `POST_NOTIFICATIONS` en Android 13+ (solicitado al activar) y `UNUserNotificationCenter` en iOS (`BGTaskSchedulerPermittedIdentifiers` ya configurado en Info.plist).
- Suscripciones por repositorio: "Repositorios vigilados" en Ajustes permite silenciar repos concretos.
- Comprobación manual inmediata desde Ajustes ("Comprobar ahora").
- Deep-link: tocar una notificación abre el detalle del PR con las sugerencias de Kody (`GET /pull-requests/suggestions`), incluso en arranque en frío.
- Pendiente: modo webhook opcional y acciones sobre sugerencias (aprobar/descartar).

## 6. Criterios de aceptación

Ver checklist completo en el [issue #1](https://github.com/eztornado/unnoficial-kodus-andorid-app/issues/1).

## 7. Fuera de alcance de HITO 1

- Publicación en Play Store / App Store.
- Widgets, watchOS/Wear OS.
- Acciones de escritura fuera del flujo de sugerencias (se definirá en hitos posteriores).
