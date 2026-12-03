# Receta para ejecutar el servidor de chat en la nube (Render).
# Hace lo mismo que hacemos a mano en el PC: compilar con Maven y arrancar con Java.

# ---- Etapa 1: COMPILAR (Maven + Java 17) ----
FROM maven:3.9-eclipse-temurin-17 AS construccion
WORKDIR /app
COPY pom.xml .
COPY src ./src
RUN mvn -q compile dependency:copy-dependencies -DincludeScope=runtime

# ---- Etapa 2: EJECUTAR (imagen pequeña, solo Java) ----
FROM eclipse-temurin:17-jre
WORKDIR /app
COPY --from=construccion /app/target/classes ./classes
COPY --from=construccion /app/target/dependency ./dependency
# La clave de Mongo NO está aquí: Render la pasa como variable de entorno MONGODB_URI.
# El puerto tampoco: Render lo pasa en PORT y ServidorWebSocket lo lee.
# En Linux el separador del classpath es ":" (en Windows ";").
CMD ["java", "-cp", "classes:dependency/*", "es.udit.chat.ServidorWebSocket"]
