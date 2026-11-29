package es.uditflix;

import java.util.concurrent.ConcurrentHashMap;

public class GestorPlazas {
    private final int capacidad = 2;
    private int operacionesActivas = 0;
    private int maximoSimultaneo = 0;
    private final ConcurrentHashMap<String, EstadoTranscodificacion> estados;

    public GestorPlazas(ConcurrentHashMap<String, EstadoTranscodificacion> estados) {
        this.estados = estados;
    }

    public synchronized void reservarPlaza(String nombre) throws InterruptedException {
        while (operacionesActivas >= capacidad) {
            estados.put(nombre, EstadoTranscodificacion.EN_ESPERA);
            System.out.println("[ESPERA] " + nombre + " espera una plaza. Activas: " + operacionesActivas);
            wait();
        }
        operacionesActivas++;
        if (operacionesActivas > maximoSimultaneo) maximoSimultaneo = operacionesActivas;
        estados.put(nombre, EstadoTranscodificacion.TRANSCODIFICANDO);
        System.out.println("[INICIO] " + nombre + " comienza. Activas: " + operacionesActivas);
    }

    public synchronized void liberarPlaza(String nombre) {
        operacionesActivas--;
        System.out.println("[LIBERACION] " + nombre + " libera una plaza. Activas: " + operacionesActivas);
        notifyAll();
    }

    public synchronized int getMaximoSimultaneo() { return maximoSimultaneo; }
    public synchronized int getOperacionesActivas() { return operacionesActivas; }
}
