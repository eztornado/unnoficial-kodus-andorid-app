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
| [HITO 1](https://github.com/eztornado/unnoficial-kodus-andorid-app/issues/1) | Conexión self-hosted, paridad con panel web y notificaciones nativas de PRs | ✅ **Completado** — [`v1.0.0`](https://github.com/eztornado/unnoficial-kodus-andorid-app/releases/tag/v1.0.0) |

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

### Solución de problemas de conexión

En Kodus self-hosted el **API (NestJS) y el panel web (Next.js) son servicios distintos**: el web suele estar publicado en el 443 con sesión de navegador (Auth.js), y el API corre en otro contenedor/puerto (típicamente `3001`, publicado como `3331` en `docker-compose.prod.yml`). Errores frecuentes:

- *"Tu instancia redirige el API al login del panel web (Auth.js)"*: tu proxy manda las peticiones del API al panel, que responde con la página de login en HTML; el token Bearer de la app nunca pasa. Solución: enruta el API en tu reverse proxy (p. ej. `https://dominio/api → api:3001`, o un subdominio `api.dominio`) **sin** pasar por el middleware de sesión del web, y usa esa URL en el onboarding.
- *"La instancia devolvió HTML … en vez de JSON"*: la URL configurada apunta a la interfaz web y no al API; revisa la ruta/puerto del API.

### Notificaciones de PRs

Desde **Ajustes → Notificaciones** activa las alertas: la app sondea la API en background (WorkManager en Android, BGTaskScheduler en iOS) cada 15/30/60 min o 4 h y notifica PRs nuevos y cambios de estado (abierto → mergeado, cambios solicitados…). **Al tocar una notificación se abre el detalle del PR** con las sugerencias de review de Kody agrupadas por severidad y archivo. Puedes silenciar repositorios concretos y comprobar manualmente con "Comprobar ahora". En Android se solicita el permiso `POST_NOTIFICATIONS` al activar; en iOS respeta Background App Refresh.

## CI

- **CI** (`.github/workflows/ci.yml`): en cada PR a `main` ejecuta `analyze` + `test` y compila un APK debug como artefacto.
- **Release** (`.github/workflows/release.yml`): al hacer push de un tag `v*` compila el APK **release**, lo adjunta a un GitHub Release y lo sube como artefacto.

### Publicar una versión

```bash
git tag v0.1.0
git push origin v0.1.0
```

El workflow valida el formato del tag, firma (opcional), ejecuta analyze + test, compila el APK release y lo publica en GitHub Releases como `kodus-mobile-<tag>.apk`.

### Firma de release (opcional)

Sin configurar nada, el APK sale firmado con la clave debug (solo para pruebas). Para una firma real, define estos secretos del repositorio y el workflow firmará automáticamente:

| Secreto | Descripción |
|---------|-------------|
| `RELEASE_KEYSTORE_BASE64` | Keystore `.jks` codificado en base64 (`base64 -w0 upload-keystore.jks`) |
| `RELEASE_KEYSTORE_PASSWORD` | Contraseña del keystore |
| `RELEASE_KEY_ALIAS` | Alias de la clave |
| `RELEASE_KEY_PASSWORD` | Contraseña de la clave |

## Licencia

Este proyecto se distribuye como software libre; consulta el archivo de licencia cuando se añada. Kodus es AGPLv3 — este cliente es un proyecto independiente que solo consume su API y respeta su atribución.
