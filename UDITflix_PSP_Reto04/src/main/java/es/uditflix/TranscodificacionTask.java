package es.uditflix;

import java.util.concurrent.Callable;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicInteger;

public class TranscodificacionTask implements Callable<String> {
    private final Trailer trailer;
    private final GestorPlazas gestor;
    private final ConcurrentHashMap<String, EstadoTranscodificacion> estados;
    private final AtomicInteger completadas;

    public TranscodificacionTask(Trailer trailer, GestorPlazas gestor,
            ConcurrentHashMap<String, EstadoTranscodificacion> estados,
            AtomicInteger completadas) {
        this.trailer = trailer;
        this.gestor = gestor;
        this.estados = estados;
        this.completadas = completadas;
    }

    @Override
    public String call() throws Exception {
        boolean plazaReservada = false;
        String nombre = trailer.getNombre();
        try {
            gestor.reservarPlaza(nombre);
            plazaReservada = true;
            Thread.sleep(trailer.getDuracionMs());
            estados.put(nombre, EstadoTranscodificacion.COMPLETADO);
            int total = completadas.incrementAndGet();
            System.out.println("[COMPLETADO] " + nombre + ". Total completadas: " + total);
            return nombre + " transcodificado correctamente";
        } catch (InterruptedException e) {
            estados.put(nombre, EstadoTranscodificacion.INTERRUMPIDO);
            Thread.currentThread().interrupt();
            throw e;
        } finally {
            if (plazaReservada) gestor.liberarPlaza(nombre);
        }
    }
}
