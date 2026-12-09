# Reto de mejora: evento UNIDO (nivel básico)

**Alumno:** Daniel Baeza Jiménez · PSP, 2.º DAM · rama `mi-chat`

## Qué he cambiado

| Archivo | Cambio |
|---|---|
| `Protocolo.java` | Constante `UNIDO` y método `unidoJson(conversacionId)`, que construye `{"evento":"UNIDO","conversacionId":"..."}`. Sigue el mismo patrón que `errorJson`. |
| `SesionCliente.java` | En `manejarUnirse`, después de `gestor.unir(...)`, se envía `UNIDO` **solo al cliente que se ha unido** (con `enviar`, no con `publicar`). |
| `ProtocoloTest.java` | Prueba nueva: el JSON de UNIDO lleva su evento y la conversación, y va en una sola línea. |
| `SesionClienteTest.java` | Prueba nueva: al unirse, el cliente recibe primero `HISTORIAL` y después `UNIDO`. |
| `prueba-websocket.html` | Muestra "Te has unido a con-general" cuando llega `UNIDO`. |

## Por qué

Antes, el cliente mandaba `UNIRSE` y no recibía ninguna respuesta si todo iba bien: no podía saber si ya podía escribir. Con `UNIDO` el servidor lo confirma. Es el evento que ya aparecía en el diseño (`docs/diseno-chat.md`, eventos del servidor), así que no me he inventado ningún evento ni campo.

## Orden de los eventos al unirse

1. `HISTORIAL`: se envía **antes** de unir al cliente, para que ningún mensaje nuevo le llegue antes que el historial.
2. Se une al cliente en el `GestorConversaciones`.
3. `UNIDO`: confirma la entrada.

## Seguridad entre hilos

No he añadido datos compartidos nuevos. `UNIDO` se envía con `SesionCliente.enviar`, que es `synchronized`: si otro hilo está repartiendo un mensaje a este mismo cliente a la vez, las dos escrituras no se mezclan en la conexión.

## Cómo se prueba

- `mvn test` → **20 pruebas en verde** (18 de los pasos 1 a 7 y 2 nuevas del reto).
- A mano: arrancar `ServidorWebSocket`, abrir `http://localhost:5500/prueba-websocket.html` y conectar. Aparece "Te has unido a con-general".
- Con `ClienteConsola` (TCP) se ve la línea `<< {"evento":"UNIDO","conversacionId":"con-general"}`.

---

# Pasos 8 y 9: app Flutter, nube y APK

| Qué | Dónde |
|---|---|
| Servidor en la nube (Render, Docker) | `wss://udit-chat-daniel.onrender.com` |
| Base de datos | MongoDB Atlas, base `udit_chat`, colección `mensajes` |
| App Flutter | `app/lib/main.dart` (pantalla de nombre y pantalla de chat) |
| APK | [Descarga directa](https://drive.usercontent.google.com/download?id=1NiXm82Fy4pB-Q6rBF1VlRU2CcEjR0Uqe&export=download&confirm=t) · [ver en Drive](https://drive.google.com/file/d/1NiXm82Fy4pB-Q6rBF1VlRU2CcEjR0Uqe/view?usp=sharing) |
| Id. de la app en Android | `es.udit.chat.danielbaeza` (nombre visible: «UDIT Chat Daniel») |
| Código QR del APK | `qr-apk-udit-chat.png` |
| Versión web (Flutter web) | https://udit-chat-daniel-web.onrender.com · QR: `qr-web-udit-chat.png` |

| APK (Android) | Web (cualquier navegador) |
|---|---|
| ![QR para descargar el APK](qr-apk-udit-chat.png) | ![QR de la versión web](qr-web-udit-chat.png) |

**Cómo se ha hecho**

- `chat/Dockerfile` compila con Maven y arranca `ServidorWebSocket` con un JRE pequeño. Render lo construye desde la rama `mi-chat` (carpeta `reto05-chat-demo/chat`).
- La clave de MongoDB **no** está en el código ni en la imagen: Render la recibe como variable de entorno `MONGODB_URI`. El puerto lo pone Render en `PORT` y el servidor lo lee.
- La app elige el servidor al compilar, sin cambiar el código:
  `flutter build apk --release --dart-define=SERVIDOR=wss://udit-chat-daniel.onrender.com`
- El `AndroidManifest.xml` declara el permiso `INTERNET`, sin el cual el APK de release no conecta.
- La app habla el mismo protocolo que la página HTML y la consola: envía `UNIRSE` y `ENVIAR`, y trata `HISTORIAL`, `UNIDO`, `MENSAJE` y `ERROR`. Muestra la hora de cada mensaje.
- El identificador de la app (`applicationId`) es propio. El de ejemplo, `com.example.udit_chat`, coincidía con el de la app del profesor (creada con el mismo `flutter create`) y Android no dejaba instalar una encima de la otra.
- El QR descarga el APK directamente (sin pasar por la página de Drive). Al instalar: permitir «Instalar apps desconocidas» y, si avisa Play Protect, «Más detalles → Instalar igualmente» (la app no viene de Google Play).
- **Diseño de la app**: pantalla de bienvenida con degradado, avatares con la inicial y un color propio por persona, burbujas al estilo de una app de mensajería (las propias a la derecha), mensajes seguidos agrupados, separadores «Hoy/Ayer», hora en cada mensaje, indicador de estado (En línea / Conectando / Reconectando) y modo oscuro automático.
- **Conexión robusta**: si el servidor de Render está dormido o se corta la conexión, la app lo avisa y **reconecta sola** (un vigilante corta los intentos que se quedan colgados más de 12 s). Al reconectar, el servidor vuelve a mandar el `HISTORIAL`.
- **Versión web**: el mismo `main.dart` compilado con `flutter build web` se publica en Render como sitio estático (carpeta `chat-web/`). El sitio estático no se duerme; el servidor del chat sí.
- El APK no se sube a Git (`build/` está en el `.gitignore` de Flutter); se comparte por Drive con este QR.

**Nota:** el plan gratuito de Render se duerme tras un rato sin uso; la primera conexión puede tardar cerca de un minuto.
