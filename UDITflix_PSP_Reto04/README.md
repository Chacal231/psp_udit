# PSP · Reto 04 · Prueba A — UDITflix

**Gestor concurrente de transcodificación de tráilers**

## 1. Problema y objetivo

UDITflix necesita procesar un lote de seis tráilers, pero la máquina solo permite realizar **dos transcodificaciones simultáneas**. El objetivo es ejecutar las tareas de forma concurrente, controlar las dos plazas compartidas y consultar el estado de cada tráiler.

La solución separa dos responsabilidades:

- `ExecutorService` administra los hilos que ejecutan las tareas.
- `GestorPlazas` controla el recurso compartido y garantiza que nunca haya más de dos operaciones activas.

## 2. Lote de tráilers

| Tráiler | Duración simulada |
|---|---:|
| `intro.mp4` | 1.400 ms |
| `teaser.mp4` | 2.100 ms |
| `episodio-1.mp4` | 1.800 ms |
| `creditos.mp4` | 900 ms |
| `avance.mp4` | 1.200 ms |
| `final.mp4` | 1.600 ms |

Las duraciones se simulan mediante `Thread.sleep()`.

## 3. Planificación

1. Definir los seis tráilers y sus duraciones.
2. Crear un gestor centralizado con dos plazas.
3. Enviar una tarea por tráiler al pool y conservar sus objetos `Future`.
4. Registrar los estados de cada tarea y contar las finalizaciones.
5. Recuperar los resultados, cerrar el pool y mostrar un resumen.
6. Ejecutar el programa tres veces y comprobar que el máximo simultáneo no supera dos.

## 4. Arquitectura del proyecto

El código se encuentra en `src/main/java/es/uditflix/`.

| Clase | Responsabilidad |
|---|---|
| `Trailer` | Guarda el nombre del archivo y su duración simulada. |
| `EstadoTranscodificacion` | Define los estados `PENDIENTE`, `EN_ESPERA`, `TRANSCODIFICANDO`, `COMPLETADO` e `INTERRUMPIDO`. |
| `GestorPlazas` | Controla las dos plazas con métodos sincronizados, `wait()` y `notifyAll()`. También registra el máximo simultáneo. |
| `TranscodificacionTask` | Representa una tarea `Callable`, simula el trabajo y libera la plaza en `finally`. |
| `Main` | Prepara el lote, crea el pool, envía las tareas, recupera los `Future` y muestra el resumen. |

## 5. Conceptos de concurrencia utilizados

### `synchronized`, `wait()` y `notifyAll()`

Los métodos `reservarPlaza()` y `liberarPlaza()` están declarados `synchronized`. Así, solo un hilo a la vez modifica el número de plazas y de operaciones activas.

Cuando no quedan plazas, `reservarPlaza()` comprueba la condición con un `while` y el hilo ejecuta `wait()`. Al terminar una tarea, `liberarPlaza()` devuelve la plaza y llama a `notifyAll()` para avisar a los hilos que esperan. Se utiliza `while` y no `if` porque un hilo debe volver a comprobar la condición al despertarse: otro hilo puede haber reservado ya la plaza o puede producirse un despertar espurio.

### `ExecutorService` y `Future`

El pool se crea con seis hilos para poder enviar el lote de forma concurrente. Esto **no significa que se puedan transcodificar seis vídeos a la vez**: el límite real lo aplica `GestorPlazas`, que solo contiene dos plazas. Cada tarea se envía mediante `submit()`, se guarda el `Future` y se recoge el resultado con `get()`. Al terminar los envíos se llama a `shutdown()` y se espera el cierre mediante `awaitTermination()`.

### `AtomicInteger` y `ConcurrentHashMap`

`AtomicInteger` cuenta las transcodificaciones completadas de forma segura entre hilos. `ConcurrentHashMap` guarda el estado de cada tráiler, evitando usar un `HashMap` normal para las actualizaciones concurrentes.

### Liberación segura con `finally`

Cada tarea empieza con `plazaReservada = false`. La variable cambia a `true` únicamente después de que el gestor haya concedido una plaza. El bloque `finally` libera la plaza solo cuando esa variable es `true`. De este modo, una tarea que haya sido interrumpida mientras esperaba no libera una plaza que nunca llegó a reservar.

## 6. Análisis de interbloqueo e inanición

### Interbloqueo (*deadlock*)

Puede ocurrir si dos tareas necesitan los recursos compartidos **Catálogo** y **Almacén**:

- La tarea A obtiene primero Catálogo y después solicita Almacén.
- La tarea B obtiene primero Almacén y después solicita Catálogo.

A mantiene Catálogo mientras espera Almacén, pero B mantiene Almacén mientras espera Catálogo. Ninguna puede continuar ni liberar el recurso que ya tiene, por lo que ambas podrían quedarse bloqueadas indefinidamente.

**Prevención:** establecer un orden global para adquirir recursos. Por ejemplo, todas las tareas deben solicitar primero Catálogo y después Almacén. Si todas respetan el mismo orden, se evita la espera circular descrita.

### Inanición (*starvation*)

La inanición sucede cuando un hilo espera durante mucho tiempo y no consigue acceder al recurso porque otros hilos lo obtienen repetidamente antes que él. Una política de acceso no justa puede permitir que tareas que llegan más tarde adelanten a una que lleva esperando. `notifyAll()` despierta a los hilos que esperan, pero por sí solo no garantiza un orden justo de adquisición.

## 7. Ejecución del proyecto

### Desde IntelliJ IDEA

1. Abre la carpeta `UDITflix_PSP_Reto04` como proyecto.
2. Comprueba que el proyecto utiliza un JDK (Java 17 o superior).
3. Abre `src/main/java/es/uditflix/Main.java`.
4. Ejecuta el método `main`.

### Desde Windows (terminal)

Desde la carpeta raíz del proyecto, ejecuta:

```bat
run.bat
```

### Desde macOS o Linux (terminal)

Desde la carpeta raíz del proyecto, ejecuta:

```bash
mkdir -p out
javac -encoding UTF-8 -d out src/main/java/es/uditflix/*.java
java -cp out es.uditflix.Main
```

## 8. Pruebas y evidencias

Se han realizado tres ejecuciones completas del programa. Las salidas de consola se guardan en `evidencias/ejecucion_1.txt`, `evidencias/ejecucion_2.txt` y `evidencias/ejecucion_3.txt`.

| Ejecución | Tareas enviadas | Tareas completadas | Máximo simultáneo | Tareas que esperaron | Resultado |
|---|---:|---:|---:|---|---|
| 1 | 6 | 6 | 2 | `avance.mp4`, `creditos.mp4`, `episodio-1.mp4`, `teaser.mp4` | Correcto; 0 activas al finalizar |
| 2 | 6 | 6 | 2 | `avance.mp4`, `creditos.mp4`, `episodio-1.mp4`, `teaser.mp4` | Correcto; 0 activas al finalizar |
| 3 | 6 | 6 | 2 | `avance.mp4`, `creditos.mp4`, `episodio-1.mp4`, `teaser.mp4` | Correcto; 0 activas al finalizar |

En las tres trazas se puede comprobar que las seis tareas se envían, las que no encuentran plaza pasan a `EN_ESPERA`, las operaciones comienzan y terminan, y cada finalización libera su plaza. El resumen final comprueba que el máximo simultáneo es como máximo dos y que no quedan operaciones activas.

## 9. Diario de decisiones

- Se ha utilizado un pool de seis hilos para enviar el lote concurrentemente y hacer visible la diferencia entre administrar hilos y limitar el recurso compartido.
- El límite de dos plazas se ha centralizado en `GestorPlazas`, en lugar de confiar en el tamaño del pool.
- Se ha utilizado `while` alrededor de `wait()` para volver a comprobar la disponibilidad tras cada despertar.
- La liberación se realiza en `finally` y se condiciona a que la tarea haya reservado realmente una plaza.
- Se ha elegido `ConcurrentHashMap` y `AtomicInteger` para actualizar el estado y el contador desde varios hilos.

## 10. Reflexión técnica

Con esta práctica se observa que crear varios hilos no basta para proteger un recurso limitado. El pool permite ejecutar tareas concurrentes, pero el gestor sincronizado es quien mantiene el límite de dos operaciones. También es importante comprobar la condición con `while`, porque despertarse no significa que la plaza siga libre. Por último, colocar la liberación en `finally` evita dejar una plaza ocupada cuando una operación termina de forma inesperada o es interrumpida después de reservarla.

## 11. Publicación en GitHub

Crea un repositorio vacío en tu cuenta de GitHub (sin añadir README ni `.gitignore`, porque ya están en este proyecto). Después, abre una terminal en la carpeta raíz del proyecto y ejecuta estos comandos, usando el nombre `UDITflix_PSP_Reto04`:

```bash
git init
git add .
git commit -m "PSP Reto 04 Prueba A - UDITflix"
git branch -M main
git remote add origin https://github.com/Chacal231/psp_udit/UDITflix_PSP_Reto04.git
git push -u origin main
```

## 12. Entrega

- **Perfil de GitHub:** https://github.com/Chacal231
- **Repositorio del reto:** pendiente de crear. Si utilizas el nombre `UDITflix_PSP_Reto04`, la URL será https://github.com/Chacal231/udit_psp/UDITflix_PSP_Reto04

Antes de entregar, publica esta misma carpeta en GitHub y comprueba que el ZIP contiene la misma versión del código.
