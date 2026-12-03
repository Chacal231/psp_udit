package es.udit.chat;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;

/**
 * Guarda los mensajes en una lista en memoria. Se pierden al apagar el
 * servidor. Sirve para las pruebas y para arrancar sin MongoDB.
 */
public class MemoriaRepositorioMensajes implements RepositorioMensajes {

    // Lista segura para varios hilos: cada hilo de cliente puede guardar
    // a la vez que otro lee el historial.
    private final List<Mensaje> mensajes = new CopyOnWriteArrayList<>();

    @Override
    public void guardar(Mensaje mensaje) {
        mensajes.add(mensaje);
    }

    @Override
    public List<Mensaje> ultimos(String conversacionId, int limite) {
        List<Mensaje> deLaConversacion = new ArrayList<>();
        for (Mensaje m : mensajes) { // la lista ya está en orden de llegada
            if (m.conversacionId().equals(conversacionId)) {
                deLaConversacion.add(m);
            }
        }
        // Nos quedamos solo con los "limite" más recientes (los del final).
        int desde = Math.max(0, deLaConversacion.size() - limite);
        return new ArrayList<>(deLaConversacion.subList(desde, deLaConversacion.size()));
    }
}
