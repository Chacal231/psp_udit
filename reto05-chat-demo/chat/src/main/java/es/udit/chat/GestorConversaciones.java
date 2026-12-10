package es.udit.chat;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Guarda quién está en cada conversación y reparte los mensajes.
 *
 * ES UN OBJETO COMPARTIDO: lo usan a la vez todos los hilos del servidor
 * (uno por cliente). Por eso usa estructuras seguras para varios hilos.
 */
public class GestorConversaciones {

    // conversacionId -> conjunto de clientes unidos a ella.
    // ConcurrentHashMap permite que varios hilos lean y modifiquen el mapa
    // a la vez sin corromperlo (con un HashMap normal NO sería seguro).
    private final Map<String, Set<CanalCliente>> conversaciones = new ConcurrentHashMap<>();

    // ===== PRIVADO: nombre de usuario -> su conexión. Sirve para:
    //  - no dejar que dos personas usen el mismo nombre a la vez,
    //  - saber quién está conectado (evento USUARIOS),
    //  - hacer llegar un mensaje privado aunque el otro no haya abierto el chat.
    // También es un ConcurrentHashMap: lo tocan todos los hilos.
    private final Map<String, CanalCliente> usuarios = new ConcurrentHashMap<>();

    // ===== MONGO: el contador AtomicLong se sustituye por UUID =====
    // Con persistencia, un contador volvería a 1 al reiniciar el servidor y
    // repetiría ids que ya están guardados. Un UUID es único aunque se
    // reinicie, y UUID.randomUUID() es seguro para varios hilos.

    /** Cuántos mensajes anteriores se mandan al unirse. */
    public static final int TAMANO_HISTORIAL = 50;

    // ===== MONGO: dónde se guardan los mensajes (memoria o MongoDB) =====
    private final RepositorioMensajes repositorio;

    /** Sin base de datos: guarda los mensajes en memoria (pruebas, ServidorChat). */
    public GestorConversaciones() {
        this(new MemoriaRepositorioMensajes());
    }

    /** Con el repositorio que se elija (por ejemplo MongoRepositorioMensajes). */
    public GestorConversaciones(RepositorioMensajes repositorio) {
        this.repositorio = repositorio;
    }

    /** Añade un cliente a una conversación (la crea si no existía). */
    public void unir(String conversacionId, CanalCliente canal) {
        conversaciones
                // computeIfAbsent es atómico: si dos hilos crean la misma
                // conversación a la vez, solo se crea un conjunto.
                .computeIfAbsent(conversacionId, id -> ConcurrentHashMap.newKeySet())
                .add(canal);
    }

    /** Saca a un cliente de una conversación. */
    public void salir(String conversacionId, CanalCliente canal) {
        Set<CanalCliente> unidos = conversaciones.get(conversacionId);
        if (unidos != null) {
            unidos.remove(canal);
        }
    }

    /** Saca a un cliente de TODAS las conversaciones (cuando se desconecta). */
    public void salirDeTodas(CanalCliente canal) {
        for (Set<CanalCliente> unidos : conversaciones.values()) {
            unidos.remove(canal);
        }
        // ===== PRIVADO: deja libre su nombre y avisa a los demás de que se ha ido.
        if (usuarios.values().remove(canal)) {
            avisarUsuarios();
        }
    }

    // ------------------------------------------------------------------
    // ===== PRIVADO: usuarios conectados
    // ------------------------------------------------------------------

    /**
     * Reserva un nombre para esta conexión. Devuelve false si otra conexión
     * ya lo está usando. putIfAbsent es ATÓMICO: si dos hilos intentan coger
     * el mismo nombre a la vez, solo uno lo consigue (sin synchronized).
     */
    public boolean registrarUsuario(String nombre, CanalCliente canal) {
        CanalCliente anterior = usuarios.putIfAbsent(nombre, canal);
        return anterior == null || anterior == canal;
    }

    /** Nombres conectados ahora mismo, en orden alfabético. */
    public List<String> usuariosConectados() {
        List<String> nombres = new ArrayList<>(usuarios.keySet());
        nombres.sort(String.CASE_INSENSITIVE_ORDER);
        return nombres;
    }

    /** Manda a todos los conectados la lista actualizada de usuarios. */
    public void avisarUsuarios() {
        String json = Protocolo.usuariosJson(usuariosConectados());
        for (CanalCliente canal : usuarios.values()) {
            try {
                canal.enviar(json);
            } catch (RuntimeException e) {
                System.err.println("No se pudo avisar a un cliente: " + e.getMessage());
            }
        }
    }

    /** ¿Está este cliente en la conversación? Sirve para el error NO_PARTICIPANTE. */
    public boolean estaUnido(String conversacionId, CanalCliente canal) {
        Set<CanalCliente> unidos = conversaciones.get(conversacionId);
        return unidos != null && unidos.contains(canal);
    }

    /**
     * Crea el mensaje y lo reparte a todos los unidos a la conversación.
     * El SERVIDOR pone el id y la fecha, no el cliente (ver docs/diseno-chat.md).
     * Devuelve el mensaje creado.
     *
     * LIMITACIÓN CONOCIDA: si dos hilos publican a la vez, dos clientes
     * podrían recibir los mensajes en distinto orden. Es un buen reto de
     * clase: ¿cómo se arregla? (pista: la palabra clave synchronized).
     */
    public Mensaje publicar(String conversacionId, String emisorId, String texto) {
        Mensaje mensaje = new Mensaje(
                "msg-" + UUID.randomUUID(), // único aunque el servidor se reinicie
                conversacionId,
                emisorId,
                texto,
                Instant.now().toString()); // fecha UTC en formato ISO 8601

        // ===== MONGO: primero se guarda. Si la base de datos falla, el chat
        // en tiempo real sigue funcionando: avisamos y repartimos igual.
        try {
            repositorio.guardar(mensaje);
        } catch (RuntimeException e) {
            System.err.println("No se pudo guardar el mensaje: " + e.getMessage());
        }

        // ===== PRIVADO: en un chat privado, el mensaje tiene que llegar al otro
        // aunque todavía no haya abierto ese chat. Si está conectado, lo unimos.
        for (String participante : Protocolo.participantes(conversacionId)) {
            CanalCliente canal = usuarios.get(participante);
            if (canal != null) {
                unir(conversacionId, canal);
            }
        }

        // Convertimos a JSON UNA sola vez y se lo mandamos a todos.
        String json = Protocolo.mensajeJson(mensaje);

        Set<CanalCliente> unidos = conversaciones.get(conversacionId);
        if (unidos != null) {
            // Recorrer un conjunto concurrente es seguro aunque otro hilo
            // entre o salga mientras tanto.
            for (CanalCliente canal : unidos) {
                try {
                    canal.enviar(json);
                } catch (RuntimeException e) {
                    // Si un cliente falla, los demás deben recibirlo igual.
                    System.err.println("No se pudo enviar a un cliente: " + e.getMessage());
                }
            }
        }
        return mensaje;
    }

    /** ===== MONGO: los últimos mensajes de una conversación, en orden. */
    public List<Mensaje> historial(String conversacionId) {
        return repositorio.ultimos(conversacionId, TAMANO_HISTORIAL);
    }
}