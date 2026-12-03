package es.udit.chat;

import com.mongodb.ConnectionString;
import com.mongodb.MongoClientSettings;
import com.mongodb.client.MongoClient;
import com.mongodb.client.MongoClients;
import com.mongodb.client.MongoCollection;
import com.mongodb.client.model.Filters;
import com.mongodb.client.model.Indexes;
import com.mongodb.client.model.Sorts;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Date;
import java.util.List;
import java.util.concurrent.TimeUnit;
import org.bson.Document;

/**
 * Guarda los mensajes en MongoDB (base de datos udit_chat, colección mensajes).
 *
 * MongoDB no tiene tablas ni filas: tiene COLECCIONES de DOCUMENTOS, que son
 * parecidos a un JSON. Por eso un Mensaje se guarda casi tal cual.
 *
 * El MongoClient es seguro para varios hilos y se crea UNA sola vez: todos
 * los hilos de los clientes lo comparten.
 */
public class MongoRepositorioMensajes implements RepositorioMensajes {

    private final MongoClient cliente;
    private final MongoCollection<Document> coleccion;

    public MongoRepositorioMensajes(String uri) {
        MongoClientSettings ajustes = MongoClientSettings.builder()
                .applyConnectionString(new ConnectionString(uri))
                // 30 s: en un servidor con poca CPU (Render gratis) 5 s no bastaban.
                .applyToClusterSettings(b -> b.serverSelectionTimeout(30, TimeUnit.SECONDS))
                .build();
        this.cliente = MongoClients.create(ajustes);
        this.coleccion = cliente.getDatabase("udit_chat").getCollection("mensajes");

        // Índice por conversación y fecha: acelera "mensajes de una conversación
        // ordenados por fecha". Además OBLIGA a conectar ya al arrancar: si la
        // clave o la red están mal, el servidor se para aquí con un error claro.
        coleccion.createIndex(Indexes.ascending("conversacionId", "enviadoEn"));
    }

    @Override
    public void guardar(Mensaje m) {
        Document documento = new Document("_id", m.id()) // el id del servidor es la clave
                .append("conversacionId", m.conversacionId())
                .append("emisorId", m.emisorId())
                .append("texto", m.texto())
                // Fecha como Date de Mongo, no como texto: así se puede ordenar bien.
                .append("enviadoEn", Date.from(Instant.parse(m.enviadoEn())));
        coleccion.insertOne(documento);
    }

    @Override
    public List<Mensaje> ultimos(String conversacionId, int limite) {
        List<Mensaje> resultado = new ArrayList<>();
        // Pedimos los más NUEVOS primero (descendente) para que limit() se quede
        // con los últimos, y después les damos la vuelta.
        for (Document d : coleccion.find(Filters.eq("conversacionId", conversacionId))
                .sort(Sorts.descending("enviadoEn"))
                .limit(limite)) {
            resultado.add(new Mensaje(
                    d.getString("_id"),
                    d.getString("conversacionId"),
                    d.getString("emisorId"),
                    d.getString("texto"),
                    d.getDate("enviadoEn").toInstant().toString()));
        }
        Collections.reverse(resultado); // del más antiguo al más nuevo
        return resultado;
    }
}
