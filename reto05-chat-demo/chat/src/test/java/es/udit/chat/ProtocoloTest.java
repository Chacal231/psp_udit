package es.udit.chat;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import org.junit.jupiter.api.Test;

/**
 * Cada prueba comprueba UNA regla del protocolo.
 * Si mañana alguien cambia Protocolo y rompe una regla, la prueba avisa.
 */
class ProtocoloTest {

    @Test
    void detectaElEventoDeUnMensajeCorrecto() throws Exception {
        String json = "{\"evento\":\"UNIRSE\",\"conversacionId\":\"con-general\",\"usuarioId\":\"ana\"}";
        assertEquals("UNIRSE", Protocolo.leerEvento(json));
    }

    @Test
    void unJsonMalFormadoDaFormatoInvalido() {
        ProtocoloException e = assertThrows(ProtocoloException.class,
                () -> Protocolo.leerEvento("esto no es json {"));
        assertEquals(Protocolo.FORMATO_INVALIDO, e.getCodigo());
    }

    @Test
    void siFaltaElCampoEventoDaFormatoInvalido() {
        ProtocoloException e = assertThrows(ProtocoloException.class,
                () -> Protocolo.leerEvento("{\"texto\":\"hola\"}"));
        assertEquals(Protocolo.FORMATO_INVALIDO, e.getCodigo());
    }

    @Test
    void leeUnUnirseCorrecto() throws Exception {
        String json = "{\"evento\":\"UNIRSE\",\"conversacionId\":\"con-general\",\"usuarioId\":\"ana\"}";
        Protocolo.Unirse unirse = Protocolo.leerUnirse(json);
        assertEquals("con-general", unirse.conversacionId());
        assertEquals("ana", unirse.usuarioId());
    }

    @Test
    void unEnviarConTextoVacioDaMensajeInvalido() {
        String json = "{\"evento\":\"ENVIAR\",\"conversacionId\":\"con-general\",\"texto\":\"   \"}";
        ProtocoloException e = assertThrows(ProtocoloException.class,
                () -> Protocolo.leerEnviar(json));
        assertEquals(Protocolo.MENSAJE_INVALIDO, e.getCodigo());
    }

    @Test
    void unEnviarConTextoDemasiadoLargoDaMensajeInvalido() {
        String textoLargo = "a".repeat(Protocolo.MAX_TEXTO + 1); // 1001 caracteres
        String json = "{\"evento\":\"ENVIAR\",\"conversacionId\":\"con-general\",\"texto\":\"" + textoLargo + "\"}";
        ProtocoloException e = assertThrows(ProtocoloException.class,
                () -> Protocolo.leerEnviar(json));
        assertEquals(Protocolo.MENSAJE_INVALIDO, e.getCodigo());
    }

    @Test
    void elMensajeDelServidorLlevaSuEventoYVaEnUnaSolaLinea() throws Exception {
        Mensaje mensaje = new Mensaje(
                "msg-000001", "con-general", "ana", "Hola", "2026-11-30T10:00:00Z");

        String json = Protocolo.mensajeJson(mensaje);

        assertEquals("MENSAJE", Protocolo.leerEvento(json));
        assertFalse(json.contains("\n"), "El JSON debe ir en una sola línea");
    }

    // ===== RETO =====
    @Test
    void elUnidoLlevaSuEventoYLaConversacion() throws Exception {
        String json = Protocolo.unidoJson("con-general");

        assertEquals("UNIDO", Protocolo.leerEvento(json));
        assertEquals(true, json.contains("con-general"));
        assertFalse(json.contains("\n"), "El JSON debe ir en una sola línea");
    }

    @Test
    void elErrorDelServidorLlevaSuEventoYSuCodigo() throws Exception {
        String json = Protocolo.errorJson("NO_PARTICIPANTE", "No perteneces a la conversación");

        assertEquals("ERROR", Protocolo.leerEvento(json));
        assertEquals(true, json.contains("NO_PARTICIPANTE"));
    }

    // ===== PRIVADO =====
    @Test
    void elIdDelChatPrivadoNoDependeDelOrden() {
        assertEquals("privado:ana:luis", Protocolo.conversacionPrivada("ana", "luis"));
        assertEquals("privado:ana:luis", Protocolo.conversacionPrivada("luis", "ana"));
        assertEquals(java.util.List.of("ana", "luis"), Protocolo.participantes("privado:ana:luis"));
        assertTrue(Protocolo.participantes("con-general").isEmpty());
        assertTrue(Protocolo.participantes("privado:solo").isEmpty());
    }

    @Test
    void unNombreConDosPuntosNoSeAcepta() {
        ProtocoloException e = assertThrows(ProtocoloException.class, () -> Protocolo.leerUnirse(
                "{\"evento\":\"UNIRSE\",\"conversacionId\":\"con-general\",\"usuarioId\":\"a:b\"}"));
        assertEquals(Protocolo.FORMATO_INVALIDO, e.getCodigo());
    }
}
