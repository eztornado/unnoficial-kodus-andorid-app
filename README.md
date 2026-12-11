# Kodus Mobile (no oficial)

Cliente móvil **no oficial** para [Kodus](https://github.com/kodustech/kodus-ai) — AI code review open source y self-hosted — construido en **Flutter** para **Android** (con soporte previsto para iOS).

> ⚠️ Proyecto de comunidad, sin afiliación con Kodus / kodustech.

## Motivación

Kodus no dispone de aplicación nativa móvil. Este proyecto busca portar la experiencia del panel web a una app móvil que:

- Se conecte a **instancias self-hosted** (URL y credenciales configurables) y también a Kodus Cloud.
- Cubra **todas las funcionalidades del panel web** (cockpit, PRs, sugerencias de review, issues, BYOK, token usage, settings…).
- Emita **notificaciones nativas del sistema** cuando entren PRs nuevos y cuando cambien de estado.

## Roadmap

| Hito | Descripción | Estado |
|------|-------------|--------|
| [HITO 1](https://github.com/eztornado/unnoficial-kodus-andorid-app/issues/1) | Conexión self-hosted, paridad con panel web y notificaciones nativas de PRs | 🚧 En desarrollo |

## Estado actual

El proyecto está en fase de definición. La especificación técnica del primer hito está en [`docs/HITO-1.md`](docs/HITO-1.md).

## Compilación

Requisitos: [Flutter SDK](https://docs.flutter.dev/get-started/install) ≥ 3.50 (canales estable).

```bash
flutter pub get
flutter run            # dispositivo/emulador conectado
flutter analyze        # análisis estático
flutter test           # tests
flutter build apk      # build release de Android
```

La primera vez que abras la app se mostrará el onboarding: introduce la URL de tu instancia self-hosted (ej. `https://kodus.midominio.com`) y un token de API. El token se guarda cifrado en el dispositivo.

### Notificaciones de PRs

Desde **Ajustes → Notificaciones** activa las alertas: la app sondea la API en background (WorkManager en Android, BGTaskScheduler en iOS) cada 15/30/60 min o 4 h y notifica PRs nuevos y cambios de estado (abierto → mergeado, cambios solicitados…). **Al tocar una notificación se abre el detalle del PR** con las sugerencias de review de Kody agrupadas por severidad y archivo. Puedes silenciar repositorios concretos y comprobar manualmente con "Comprobar ahora". En Android se solicita el permiso `POST_NOTIFICATIONS` al activar; en iOS respeta Background App Refresh.

## CI

GitHub Actions (`.github/workflows/ci.yml`) ejecuta `analyze` + `test` y compila un APK debug en cada PR a `main`.

## Licencia

Este proyecto se distribuye como software libre; consulta el archivo de licencia cuando se añada. Kodus es AGPLv3 — este cliente es un proyecto independiente que solo consume su API y respeta su atribución.
