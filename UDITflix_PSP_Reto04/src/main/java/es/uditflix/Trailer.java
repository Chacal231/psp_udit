package es.uditflix;

public class Trailer {
    private final String nombre;
    private final int duracionMs;

    public Trailer(String nombre, int duracionMs) {
        this.nombre = nombre;
        this.duracionMs = duracionMs;
    }

    public String getNombre() { return nombre; }
    public int getDuracionMs() { return duracionMs; }
}
