package es.udit.chat;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;
import org.junit.jupiter.api.Test;

/**
 * Prueba la lógica del chat SIN RED: en vez de un socket, cada sesión
 * escribe en una lista. Es posible gracias a que SesionCliente recibe
 * "cómo escribir" como una función (Consumer<String>).
 */
class SesionClienteTest {

    private static final String UNIRSE_ANA =
            "{\"evento\":\"UNIRSE\",\"conversacionId\":\"con-general\",\"usuarioId\":\"ana\"}";
    private static final String UNIRSE_LUIS =
            "{\"evento\":\"UNIRSE\",\"conversacionId\":\"con-general\",\"usuarioId\":\"luis\"}";
    private static final String ENVIAR_HOLA =
            "{\"evento\":\"ENVIAR\",\"conversacionId\":\"con-general\",\"texto\":\"Hola\"}";

    @Test
    void alUnirseYEnviarElMensajeLlegaATodosConElEmisorCorrecto() throws Exception {
        GestorConversaciones gestor = new GestorConversaciones();
        List<String> paraAna = new CopyOnWriteArrayList<>();
        List<String> paraLuis = new CopyOnWriteArrayList<>();
        SesionCliente ana = new SesionCliente(gestor, paraAna::add);
        SesionCliente luis = new SesionCliente(gestor, paraLuis::add);

        ana.procesar(UNIRSE_ANA);
        luis.procesar(UNIRSE_LUIS);

        // ===== MONGO: cambio a propósito. Al unirse, lo PRIMERO que llega
        // ahora es un HISTORIAL (vacío, porque aún no hay mensajes).
        assertEquals(Protocolo.HISTORIAL, Protocolo.leerEvento(paraLuis.get(0)));

        ana.procesar(ENVIAR_HOLA);

        // Los dos reciben el mensaje (también quien lo envía).
        String ultimoDeLuis = paraLuis.get(paraLuis.size() - 1);
        assertEquals(Protocolo.MENSAJE, Protocolo.leerEvento(ultimoDeLuis));
        assertTrue(ultimoDeLuis.contains("\"emisorId\":\"ana\""), "El emisor lo pone el servidor");
        assertEquals(Protocolo.MENSAJE, Protocolo.leerEvento(paraAna.get(paraAna.size() - 1)));
    }

    // ===== RETO: el cliente recibe UNIDO al entrar en la conversación =====
    @Test
    void alUnirseRecibeHistorialYDespuesUnido() throws Exception {
        GestorConversaciones gestor = new GestorConversaciones();
        List<String> recibidos = new CopyOnWriteArrayList<>();
        SesionCliente ana = new SesionCliente(gestor, recibidos::add);

        ana.procesar(UNIRSE_ANA);

        assertEquals(2, recibidos.size());
        assertEquals(Protocolo.HISTORIAL, Protocolo.leerEvento(recibidos.get(0)));
        assertEquals(Protocolo.UNIDO, Protocolo.leerEvento(recibidos.get(1)));
        assertTrue(recibidos.get(1).contains("\"conversacionId\":\"con-general\""));
    }

    @Test
    void siEnviaSinHaberseUnidoRecibeNoParticipante() throws Exception {
        GestorConversaciones gestor = new GestorConversaciones();
        List<String> recibidos = new CopyOnWriteArrayList<>();
        SesionCliente ana = new SesionCliente(gestor, recibidos::add);

        ana.procesar(ENVIAR_HOLA); // no ha enviado UNIRSE antes

        assertEquals(1, recibidos.size());
        assertEquals(Protocolo.ERROR, Protocolo.leerEvento(recibidos.get(0)));
        assertTrue(recibidos.get(0).contains(Protocolo.NO_PARTICIPANTE));
    }

    @Test
    void unEventoDesconocidoDaFormatoInvalido() throws Exception {
        GestorConversaciones gestor = new GestorConversaciones();
        List<String> recibidos = new CopyOnWriteArrayList<>();
        SesionCliente ana = new SesionCliente(gestor, recibidos::add);

        ana.procesar("{\"evento\":\"BAILAR\"}");

        assertEquals(1, recibidos.size());
        assertTrue(recibidos.get(0).contains(Protocolo.FORMATO_INVALIDO));
    }
}
