package es.udit.chat;

import java.util.List;

/**
 * Dónde se guardan los mensajes. Es una interfaz: el gestor sabe QUÉ puede
 * hacer (guardar y consultar), pero no DÓNDE. Hay dos implementaciones:
 * MemoriaRepositorioMensajes (pruebas y arranque sin base de datos) y
 * MongoRepositorioMensajes (MongoDB Atlas). Cambiar de base de datos no
 * obliga a tocar el resto del servidor.
 */
public interface RepositorioMensajes {

    /** Guarda un mensaje ya creado por el servidor. */
    void guardar(Mensaje mensaje);

    /** Devuelve los últimos mensajes de una conversación, del más antiguo al más nuevo. */
    List<Mensaje> ultimos(String conversacionId, int limite);
}
