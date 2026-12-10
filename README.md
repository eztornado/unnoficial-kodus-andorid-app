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
| [HITO 1](https://github.com/eztornado/unnoficial-kodus-andorid-app/issues/1) | Conexión self-hosted, paridad con panel web y notificaciones nativas de PRs | 🚧 Definido |

## Estado actual

El proyecto está en fase de definición. La especificación técnica del primer hito está en [`docs/HITO-1.md`](docs/HITO-1.md).

## Compilación

*(Pendiente: se añadirá al crear el scaffold de Flutter en el HITO 1.)*

```bash
# Requisitos previos: Flutter SDK >= 3.x
flutter pub get
flutter run            # dispositivo/emulador conectado
flutter build apk      # build de Android
```

## Licencia

Este proyecto se distribuye como software libre; consulta el archivo de licencia cuando se añada. Kodus es AGPLv3 — este cliente es un proyecto independiente que solo consume su API y respeta su atribución.
