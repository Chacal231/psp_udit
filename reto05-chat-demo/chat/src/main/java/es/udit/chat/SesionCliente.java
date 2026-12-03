package es.udit.chat;

import java.util.function.Consumer;

/**
 * Representa a UN cliente conectado, sea cual sea el transporte (TCP o
 * WebSocket). Contiene la lógica del chat: qué hacer con cada evento.
 * NO sabe nada de sockets: para hablar con el cliente usa una función
 * "envio" que le da quien la crea.
 *
 * Implementa CanalCliente porque es lo que el gestor guarda en la lista
 * de unidos a cada conversación.
 */
public class SesionCliente implements CanalCliente {

    private final GestorConversaciones gestor;
    private final Consumer<String> envio; // "cómo escribirle a este cliente"

    // volatile: varios hilos pueden leer este valor, y así todos ven el último.
    private volatile String usuarioId = "anonimo";

    public SesionCliente(GestorConversaciones gestor, Consumer<String> envio) {
        this.gestor = gestor;
        this.envio = envio;
    }

    /** Procesa una línea que llegó del cliente. Es lo que antes hacía ManejadorConexion. */
    public void procesar(String linea) {
        try {
            String evento = Protocolo.leerEvento(linea);
            switch (evento) {
                case Protocolo.UNIRSE -> manejarUnirse(linea);
                case Protocolo.ENVIAR -> manejarEnviar(linea);
                default -> throw new ProtocoloException(
                        Protocolo.FORMATO_INVALIDO, "Evento desconocido: " + evento);
            }
        } catch (ProtocoloException e) {
            // Si el mensaje es inválido, se lo decimos SOLO a quien lo envió.
            enviar(Protocolo.errorJson(e.getCodigo(), e.getMessage()));
        }
    }

    private void manejarUnirse(String linea) throws ProtocoloException {
        Protocolo.Unirse unirse = Protocolo.leerUnirse(linea);
        usuarioId = unirse.usuarioId();
        // ===== MONGO: antes de unirle, le mandamos los mensajes anteriores.
        // En este orden, un mensaje nuevo nunca le llega antes que el historial.
        // (Limitación: un mensaje publicado justo entre estas dos líneas no le
        // llegaría. Es muy improbable y en una demo lo aceptamos.)
        enviar(Protocolo.historialJson(unirse.conversacionId(),
                gestor.historial(unirse.conversacionId())));
        gestor.unir(unirse.conversacionId(), this);
        // ===== RETO: confirmamos la entrada SOLO a quien se ha unido.
        // Antes de esto el cliente no sabía si el UNIRSE había funcionado.
        enviar(Protocolo.unidoJson(unirse.conversacionId()));
        System.out.println(usuarioId + " se unió a " + unirse.conversacionId());
    }

    private void manejarEnviar(String linea) throws ProtocoloException {
        Protocolo.Enviar enviar = Protocolo.leerEnviar(linea);
        if (!gestor.estaUnido(enviar.conversacionId(), this)) {
            throw new ProtocoloException(Protocolo.NO_PARTICIPANTE,
                    "No perteneces a la conversación " + enviar.conversacionId());
        }
        // El emisor lo pone el SERVIDOR (quien se unió), no el cliente.
        gestor.publicar(enviar.conversacionId(), usuarioId, enviar.texto());
    }

    /**
     * Envía un mensaje a este cliente. "synchronized" porque varios hilos
     * pueden llamarlo a la vez al repartir mensajes, y no queremos que dos
     * escrituras se mezclen en la misma conexión.
     */
    @Override
    public synchronized void enviar(String json) {
        envio.accept(json);
    }
}