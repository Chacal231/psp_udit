package es.uditflix;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

public class Main {
    public static void main(String[] args) {
        Trailer[] trailers = {
            new Trailer("intro.mp4", 1400),
            new Trailer("teaser.mp4", 2100),
            new Trailer("episodio-1.mp4", 1800),
            new Trailer("creditos.mp4", 900),
            new Trailer("avance.mp4", 1200),
            new Trailer("final.mp4", 1600)
        };

        ConcurrentHashMap<String, EstadoTranscodificacion> estados = new ConcurrentHashMap<>();
        AtomicInteger completadas = new AtomicInteger(0);
        for (Trailer trailer : trailers) estados.put(trailer.getNombre(), EstadoTranscodificacion.PENDIENTE);

        GestorPlazas gestor = new GestorPlazas(estados);
        ExecutorService pool = Executors.newFixedThreadPool(6);
        List<Future<String>> resultados = new ArrayList<>();

        System.out.println("=== UDITflix: gestor de transcodificación ===");
        System.out.println("Enviando " + trailers.length + " tareas al pool...");
        for (Trailer trailer : trailers) {
            resultados.add(pool.submit(new TranscodificacionTask(trailer, gestor, estados, completadas)));
            System.out.println("[ENVÍO] " + trailer.getNombre());
        }
        pool.shutdown();

        for (Future<String> futuro : resultados) {
            try {
                System.out.println("[RESULTADO] " + futuro.get());
            } catch (Exception e) {
                System.out.println("[ERROR] Una tarea no pudo finalizar: " + e.getMessage());
            }
        }
        try {
            if (!pool.awaitTermination(1, TimeUnit.MINUTES)) pool.shutdownNow();
        } catch (InterruptedException e) {
            pool.shutdownNow();
            Thread.currentThread().interrupt();
        }

        System.out.println("\n=== RESUMEN FINAL ===");
        System.out.println("Tareas enviadas: " + trailers.length);
        System.out.println("Tareas completadas: " + completadas.get());
        System.out.println("Maximo simultaneo observado: " + gestor.getMaximoSimultaneo());
        System.out.println("Operaciones activas al finalizar: " + gestor.getOperacionesActivas());
        System.out.println("Estados finales:");
        for (Map.Entry<String, EstadoTranscodificacion> entrada : estados.entrySet())
            System.out.println(" - " + entrada.getKey() + ": " + entrada.getValue());
    }
}
