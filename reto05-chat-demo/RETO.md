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
