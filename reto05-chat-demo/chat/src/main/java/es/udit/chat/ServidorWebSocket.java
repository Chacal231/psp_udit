package es.udit.chat;

import io.github.cdimascio.dotenv.Dotenv;
import java.net.InetSocketAddress;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import org.java_websocket.WebSocket;
import org.java_websocket.handshake.ClientHandshake;
import org.java_websocket.server.WebSocketServer;

/**
 * Transporte WebSocket: el MISMO chat que ServidorChat, pero por WebSocket.
 * WebSocket va encima de TCP: empieza como una petición HTTP y luego deja la
 * conexión abierta. Lo entienden los navegadores, los proxies y la nube.
 *
 * Diferencia con TCP: aquí NO creamos un hilo por cliente. Los hilos los
 * gestiona la librería, que nos avisa llamando a onOpen, onMessage y onClose.
 * Protocolo, GestorConversaciones y SesionCliente no cambian ni una línea.
 */
public class ServidorWebSocket extends WebSocketServer {

    // UN solo gestor, COMPARTIDO por todas las conexiones (igual que en TCP).
    private final GestorConversaciones gestor;

    // Cada conexión WebSocket tiene su SesionCliente. Es un mapa concurrente
    // porque la librería llama a onOpen/onMessage/onClose desde varios hilos.
    private final Map<WebSocket, SesionCliente> sesiones = new ConcurrentHashMap<>();

    public ServidorWebSocket(int puerto, GestorConversaciones gestor) {
        super(new InetSocketAddress(puerto));
        this.gestor = gestor;
        setReuseAddr(true); // permite rearrancar enseguida en el mismo puerto
        // ===== PRIVADO: cada 30 s comprueba que los clientes siguen vivos (ping).
        // Así una conexión muerta deja libre su nombre enseguida.
        setConnectionLostTimeout(30);
    }

    /** Se conecta un cliente nuevo: le creamos su sesión. */
    @Override
    public void onOpen(WebSocket conexion, ClientHandshake handshake) {
        // "conexion::send" = "para escribirle a este cliente, usa conexion.send(texto)"
        sesiones.put(conexion, new SesionCliente(gestor, conexion::send));
        System.out.println("Cliente WebSocket conectado: " + conexion.getRemoteSocketAddress());
    }

    /** Llega un texto del cliente: se lo pasamos a SU sesión. */
    @Override
    public void onMessage(WebSocket conexion, String texto) {
        SesionCliente sesion = sesiones.get(conexion);
        if (sesion != null) {
            sesion.procesar(texto);
        }
    }

    /** El cliente se va: lo sacamos de todas las conversaciones (como el finally de TCP). */
    @Override
    public void onClose(WebSocket conexion, int codigo, String motivo, boolean remoto) {
        SesionCliente sesion = sesiones.remove(conexion);
        if (sesion != null) {
            gestor.salirDeTodas(sesion);
        }
        System.out.println("Cliente WebSocket desconectado");
    }

    @Override
    public void onError(WebSocket conexion, Exception e) {
        // conexion es null si el error es del propio servidor (por ejemplo, puerto ocupado).
        System.err.println("Error WebSocket: " + e.getMessage());
    }

    @Override
    public void onStart() {
        System.out.println("Servidor WebSocket escuchando en el puerto " + getPort());
    }

    public static void main(String[] args) {
        // En la nube (Render) el puerto lo da la variable de entorno PORT.
        // En tu PC no existe y usamos 8080.
        String puertoEntorno = System.getenv("PORT");
        int puerto = puertoEntorno != null ? Integer.parseInt(puertoEntorno) : 8080;

        // ===== MONGO: la clave de la base de datos se lee de MONGODB_URI. =====
        // En tu PC viene del archivo .env (en chat/, ignorado por Git); en Render,
        // de una variable de entorno. NUNCA está escrita en el código.
        // ignoreIfMissing: si no hay .env, se usan solo las variables de entorno.
        Dotenv entorno = Dotenv.configure().ignoreIfMissing().load();
        String uri = entorno.get("MONGODB_URI");

        RepositorioMensajes repositorio;
        if (uri == null || uri.isBlank()) {
            System.out.println("No hay MONGODB_URI: el servidor arranca solo en memoria");
            repositorio = new MemoriaRepositorioMensajes();
        } else {
            repositorio = new MongoRepositorioMensajes(uri); // se para aquí si falla
            System.out.println("Conectado a MongoDB");
        }

        new ServidorWebSocket(puerto, new GestorConversaciones(repositorio)).start();
    }
}
