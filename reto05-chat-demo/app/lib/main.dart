import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Dirección del servidor. Se elige al compilar, sin tocar el código:
///   flutter build apk --release --dart-define=SERVIDOR=wss://udit-chat-daniel.onrender.com
const String servidor = String.fromEnvironment(
  'SERVIDOR',
  defaultValue: 'wss://udit-chat-daniel.onrender.com',
);

/// Sala común (la misma que usan la página HTML y la consola).
const String salaGeneral = 'con-general';

/// Límites que comprueba el servidor (Protocolo.java).
const int maxTexto = 1000;
const int maxNombre = 20;
const String prefijoPrivado = 'privado:';

// Colores de la marca.
const Color indigo = Color(0xFF3F51B5);
const Color violeta = Color(0xFF7C4DFF);
const LinearGradient degradado = LinearGradient(
  colors: [indigo, violeta],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

/// Claves globales: permiten mostrar avisos y abrir pantallas desde el servicio.
final GlobalKey<NavigatorState> navegador = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> mensajero =
    GlobalKey<ScaffoldMessengerState>();

void main() => runApp(const UditChatApp());

class UditChatApp extends StatelessWidget {
  const UditChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UDIT Chat',
      debugShowCheckedModeBanner: false,
      navigatorKey: navegador,
      scaffoldMessengerKey: mensajero,
      themeMode: ThemeMode.system,
      theme: ThemeData(
          useMaterial3: true, colorSchemeSeed: indigo, brightness: Brightness.light),
      darkTheme: ThemeData(
          useMaterial3: true, colorSchemeSeed: indigo, brightness: Brightness.dark),
      home: const PantallaNombre(),
    );
  }
}

// ===========================================================================
// PROTOCOLO (lado del cliente): lo mismo que Protocolo.java, en Dart
// ===========================================================================

/// Un mensaje tal como lo manda el servidor (los campos de Mensaje.java).
class Mensaje {
  final String id;
  final String conversacionId;
  final String emisorId;
  final String texto;
  final DateTime enviadoEn;

  Mensaje(this.id, this.conversacionId, this.emisorId, this.texto, this.enviadoEn);

  factory Mensaje.desdeJson(Map<String, dynamic> json) => Mensaje(
        json['id'] as String,
        json['conversacionId'] as String,
        json['emisorId'] as String,
        json['texto'] as String,
        DateTime.parse(json['enviadoEn'] as String).toLocal(),
      );
}

/// Id del chat privado entre dos personas: "privado:ana:luis" (orden alfabético).
/// Es el mismo cálculo que Protocolo.conversacionPrivada en el servidor.
String conversacionPrivada(String a, String b) =>
    a.compareTo(b) <= 0 ? '$prefijoPrivado$a:$b' : '$prefijoPrivado$b:$a';

bool esPrivada(String conversacionId) => conversacionId.startsWith(prefijoPrivado);

enum EstadoConexion { conectando, conectado, reconectando }

// ===========================================================================
// SERVICIO DE CHAT: UNA sola conexión WebSocket para toda la app.
// Las pantallas lo escuchan (ChangeNotifier) y se redibujan cuando cambia.
// ===========================================================================

class ServicioChat extends ChangeNotifier {
  ServicioChat(this.nombre) {
    _conectar();
  }

  final String nombre;
  EstadoConexion estado = EstadoConexion.conectando;

  /// true si el servidor dice que ya hay alguien conectado con este nombre.
  bool nombreRechazado = false;

  /// Mensajes de cada conversación (sala general y chats privados).
  final Map<String, List<Mensaje>> _mensajes = {};

  /// Mensajes sin leer de cada conversación.
  final Map<String, int> _noLeidos = {};

  /// Personas conectadas ahora mismo (evento USUARIOS).
  List<String> usuarios = [];

  /// Conversaciones en las que hemos entrado (se repiten al reconectar).
  final Set<String> _unidas = {salaGeneral};

  /// Conversación que se está viendo en pantalla (sus mensajes ya están leídos).
  String? _abierta;

  WebSocketChannel? _canal;
  StreamSubscription<dynamic>? _suscripcion;
  Timer? _reintento;
  Timer? _vigilante;
  int _intentos = 0;
  bool _yaConectado = false;
  bool _cerrado = false;

  // ------------------------------------------------------------- consultas

  List<Mensaje> mensajesDe(String conversacion) => _mensajes[conversacion] ?? const [];

  int noLeidosDe(String conversacion) => _noLeidos[conversacion] ?? 0;

  bool estaConectado(String usuario) => usuarios.contains(usuario);

  List<String> get otrosConectados => usuarios.where((u) => u != nombre).toList();

  /// Chats privados con algún mensaje, el más reciente primero.
  List<String> get chatsPrivados {
    final ids = _mensajes.keys.where(esPrivada).toList();
    ids.sort((a, b) => _ultimaFecha(b).compareTo(_ultimaFecha(a)));
    return ids;
  }

  DateTime _ultimaFecha(String conversacion) {
    final lista = mensajesDe(conversacion);
    return lista.isEmpty ? DateTime(2000) : lista.last.enviadoEn;
  }

  /// En "privado:ana:luis", si yo soy ana, el otro es luis.
  String otroDe(String conversacion) {
    final partes = conversacion.substring(prefijoPrivado.length).split(':');
    if (partes.length != 2) return conversacion;
    return partes[0] == nombre ? partes[1] : partes[0];
  }

  // ------------------------------------------------------------- acciones

  /// La pantalla de una conversación se abre: entramos (si hace falta) y la marcamos leída.
  void abrir(String conversacion) {
    _abierta = conversacion;
    _noLeidos.remove(conversacion);
    if (_unidas.add(conversacion) && estado == EstadoConexion.conectado) {
      _unirse(conversacion);
    }
    _avisar();
  }

  void cerrar(String conversacion) {
    if (_abierta == conversacion) _abierta = null;
  }

  void enviar(String conversacion, String texto) {
    // Solo conversación y texto: id, emisor y fecha los pone el SERVIDOR.
    _enviarJson({'evento': 'ENVIAR', 'conversacionId': conversacion, 'texto': texto});
  }

  // ------------------------------------------------------------- conexión

  Future<void> _conectar() async {
    if (_cerrado) return;
    final canal = WebSocketChannel.connect(Uri.parse(servidor));
    _canal = canal;
    _suscripcion?.cancel();
    _suscripcion = canal.stream.listen(
      _alRecibir,
      onError: (_) => _alCaerse(canal),
      onDone: () => _alCaerse(canal),
      cancelOnError: true,
    );

    // Vigilante: mientras Render se despierta, el intento puede quedarse colgado
    // (ni conecta ni da error). Si en 12 s no hay UNIDO, cortamos y reintentamos.
    _vigilante?.cancel();
    _vigilante = Timer(const Duration(seconds: 12), () {
      if (_canal == canal && estado != EstadoConexion.conectado) {
        canal.sink.close();
        _alCaerse(canal);
      }
    });

    try {
      await canal.ready;
    } catch (_) {
      _alCaerse(canal);
      return;
    }
    if (_cerrado || _canal != canal) return;

    // Primero la sala general (reserva el nombre) y después los chats privados abiertos.
    _unirse(salaGeneral);
    for (final conversacion in _unidas) {
      if (conversacion != salaGeneral) _unirse(conversacion);
    }
  }

  void _unirse(String conversacion) {
    _enviarJson({
      'evento': 'UNIRSE',
      'conversacionId': conversacion,
      'usuarioId': nombre,
    });
  }

  /// Si se corta (o el servidor de Render estaba dormido), reintentamos solos.
  void _alCaerse(WebSocketChannel canal) {
    if (_cerrado || _canal != canal) return;
    _canal = null;
    _vigilante?.cancel();
    _intentos++;
    estado = _yaConectado ? EstadoConexion.reconectando : EstadoConexion.conectando;
    _avisar();
    _reintento?.cancel();
    final espera = _yaConectado ? min(2 * _intentos, 10) : 3;
    _reintento = Timer(Duration(seconds: espera), _conectar);
  }

  void _enviarJson(Map<String, dynamic> datos) {
    _canal?.sink.add(jsonEncode(datos));
  }

  /// Cada evento del servidor: miramos el "sobre" (evento) y decidimos.
  /// Es el mismo switch que SesionCliente, visto desde el otro lado.
  void _alRecibir(dynamic linea) {
    final Map<String, dynamic> datos;
    try {
      datos = jsonDecode(linea as String) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    switch (datos['evento']) {
      case 'HISTORIAL':
        _mensajes[datos['conversacionId'] as String] = (datos['mensajes'] as List)
            .map((m) => Mensaje.desdeJson(m as Map<String, dynamic>))
            .toList();
      case 'UNIDO':
        _vigilante?.cancel();
        estado = EstadoConexion.conectado;
        _yaConectado = true;
        _intentos = 0;
      case 'USUARIOS':
        usuarios = (datos['usuarios'] as List).cast<String>();
      case 'MENSAJE':
        _alLlegarMensaje(Mensaje.desdeJson(datos['mensaje'] as Map<String, dynamic>));
      case 'ERROR':
        _alLlegarError(datos['codigo'] as String?, '${datos['mensaje']}');
    }
    _avisar();
  }

  void _alLlegarMensaje(Mensaje m) {
    final lista = _mensajes.putIfAbsent(m.conversacionId, () => []);
    if (lista.any((x) => x.id == m.id)) return;
    lista.add(m);

    final esMio = m.emisorId == nombre;
    if (!esMio && m.conversacionId != _abierta) {
      _noLeidos[m.conversacionId] = noLeidosDe(m.conversacionId) + 1;
      if (esPrivada(m.conversacionId)) _avisoPrivado(m);
    }
  }

  void _alLlegarError(String? codigo, String texto) {
    if (codigo == 'NOMBRE_EN_USO') {
      if (!_yaConectado) {
        // Al entrar: ese nombre está cogido. La pantalla de inicio lo avisa y vuelve atrás.
        nombreRechazado = true;
        _cerrado = true;
        _reintento?.cancel();
        _vigilante?.cancel();
        _canal?.sink.close();
      } else {
        // Al reconectar: nuestra conexión vieja aún no se ha cerrado en el servidor.
        // Cortamos y reintentamos en unos segundos (el servidor la limpia solo).
        final canal = _canal;
        canal?.sink.close();
        if (canal != null) _alCaerse(canal);
      }
      return;
    }
    mensajero.currentState?.showSnackBar(
      SnackBar(content: Text(texto), behavior: SnackBarBehavior.floating),
    );
  }

  /// Aviso emergente de mensaje privado, con botón para abrir el chat.
  void _avisoPrivado(Mensaje m) {
    mensajero.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Mensaje privado de ${m.emisorId}: ${m.texto}',
            maxLines: 2, overflow: TextOverflow.ellipsis),
        action: SnackBarAction(
          label: 'Abrir',
          onPressed: () => navegador.currentState?.push(MaterialPageRoute(
            builder: (_) =>
                PantallaConversacion(servicio: this, conversacionId: m.conversacionId),
          )),
        ),
      ));
  }

  void _avisar() {
    if (!_cerrado || nombreRechazado) notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    _reintento?.cancel();
    _vigilante?.cancel();
    _suscripcion?.cancel();
    _canal?.sink.close();
    super.dispose();
  }
}

// ===========================================================================
// PANTALLA 1: bienvenida y nombre
// ===========================================================================

class PantallaNombre extends StatefulWidget {
  const PantallaNombre({super.key});

  @override
  State<PantallaNombre> createState() => _PantallaNombreState();
}

class _PantallaNombreState extends State<PantallaNombre> {
  final _nombre = TextEditingController();

  @override
  void initState() {
    super.initState();
    _nombre.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  /// Evita abrir dos conexiones si se pulsa Intro y el botón casi a la vez.
  bool _entrando = false;

  Future<void> _entrar() async {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty || _entrando) return;
    _entrando = true;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PantallaInicio(nombre: nombre)),
    );
    _entrando = false; // al volver a esta pantalla se puede entrar otra vez
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final puedeEntrar = _nombre.text.trim().isNotEmpty;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: degradado),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  children: [
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.5), width: 2),
                      ),
                      child: const Icon(Icons.forum_rounded, size: 48, color: Colors.white),
                    ),
                    const SizedBox(height: 20),
                    const Text('UDIT Chat',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 36,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5)),
                    const SizedBox(height: 6),
                    Text('Sala común y chats privados en tiempo real',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85), fontSize: 15)),
                    const SizedBox(height: 32),
                    Card(
                      elevation: 8,
                      shape:
                          RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('¿Cómo te llamas?',
                                style: tema.textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text('Es el nombre que verán los demás.',
                                style: tema.textTheme.bodyMedium?.copyWith(
                                    color: tema.colorScheme.onSurfaceVariant)),
                            const SizedBox(height: 18),
                            TextField(
                              controller: _nombre,
                              autofocus: true,
                              maxLength: maxNombre,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.go,
                              // ":" separa los nombres en el id de los chats privados.
                              inputFormatters: [FilteringTextInputFormatter.deny(':')],
                              onSubmitted: (_) => _entrar(),
                              decoration: InputDecoration(
                                hintText: 'Tu nombre',
                                prefixIcon: const Icon(Icons.person_rounded),
                                filled: true,
                                counterText: '',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: puedeEntrar ? _entrar : null,
                              icon: const Icon(Icons.arrow_forward_rounded),
                              label: const Text('Entrar al chat'),
                              style: FilledButton.styleFrom(
                                backgroundColor: indigo,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                textStyle: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w600),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.cloud_rounded,
                            size: 14, color: Colors.white.withValues(alpha: 0.7)),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(servidor.replaceFirst('wss://', ''),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.7),
                                  fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// PANTALLA 2: inicio (conectados, sala general y chats privados)
// ===========================================================================

class PantallaInicio extends StatefulWidget {
  final String nombre;
  const PantallaInicio({super.key, required this.nombre});

  @override
  State<PantallaInicio> createState() => _PantallaInicioState();
}

class _PantallaInicioState extends State<PantallaInicio> {
  late final ServicioChat _servicio;
  bool _avisoNombreMostrado = false;

  @override
  void initState() {
    super.initState();
    _servicio = ServicioChat(widget.nombre);
    _servicio.addListener(_comprobarNombre);
  }

  @override
  void dispose() {
    // Al volver a la pantalla del nombre se cierra la conexión.
    _servicio.removeListener(_comprobarNombre);
    _servicio.dispose();
    super.dispose();
  }

  /// Si el nombre está cogido, lo explicamos y volvemos a la pantalla anterior.
  void _comprobarNombre() {
    if (!_servicio.nombreRechazado || _avisoNombreMostrado) return;
    _avisoNombreMostrado = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (contexto) => AlertDialog(
          icon: const Icon(Icons.person_off_rounded),
          title: const Text('Ese nombre ya está en uso'),
          content: Text('Ahora mismo hay alguien conectado como "${widget.nombre}". '
              'Elige otro nombre para entrar.'),
          actions: [
            FilledButton(
                onPressed: () => Navigator.of(contexto).pop(),
                child: const Text('Cambiar nombre')),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop();
    });
  }

  void _abrir(String conversacion) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) =>
          PantallaConversacion(servicio: _servicio, conversacionId: conversacion),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _servicio,
      builder: (context, _) {
        final tema = Theme.of(context);
        final otros = _servicio.otrosConectados;
        final privados = _servicio.chatsPrivados;

        return Scaffold(
          appBar: AppBar(
            foregroundColor: Colors.white,
            flexibleSpace:
                Container(decoration: const BoxDecoration(gradient: degradado)),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('UDIT Chat',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
                _IndicadorEstado(estado: _servicio.estado),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Tooltip(
                  message: 'Has entrado como ${widget.nombre}',
                  child: _Avatar(nombre: widget.nombre, radio: 16, conBorde: true),
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              if (_servicio.estado != EstadoConexion.conectado)
                _AvisoConexion(estado: _servicio.estado),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 24),
                      children: [
                        _Titulo('Conectados ahora (${otros.length})'),
                        SizedBox(
                          height: 104,
                          child: otros.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 20),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'No hay nadie más conectado. ¡Pasa el enlace a un compañero!',
                                      style: TextStyle(
                                          color: tema.colorScheme.onSurfaceVariant),
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(horizontal: 16),
                                  itemCount: otros.length,
                                  separatorBuilder: (_, __) => const SizedBox(width: 14),
                                  itemBuilder: (_, i) => _Conectado(
                                    nombre: otros[i],
                                    alPulsar: () => _abrir(
                                        conversacionPrivada(widget.nombre, otros[i])),
                                  ),
                                ),
                        ),
                        const _Titulo('Salas'),
                        _TarjetaConversacion(
                          servicio: _servicio,
                          conversacion: salaGeneral,
                          titulo: 'General',
                          icono: const CircleAvatar(
                            radius: 24,
                            backgroundColor: indigo,
                            child: Icon(Icons.tag_rounded, color: Colors.white),
                          ),
                          alPulsar: () => _abrir(salaGeneral),
                        ),
                        const _Titulo('Chats privados'),
                        if (privados.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                            child: Row(
                              children: [
                                Icon(Icons.lock_outline_rounded,
                                    size: 18, color: tema.colorScheme.onSurfaceVariant),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Toca a alguien de "Conectados ahora" para hablar solo con esa persona.',
                                    style: TextStyle(
                                        color: tema.colorScheme.onSurfaceVariant),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        for (final id in privados)
                          _TarjetaConversacion(
                            servicio: _servicio,
                            conversacion: id,
                            titulo: _servicio.otroDe(id),
                            icono: _Avatar(nombre: _servicio.otroDe(id), radio: 24),
                            enLinea: _servicio.estaConectado(_servicio.otroDe(id)),
                            alPulsar: () => _abrir(id),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Titulo extends StatelessWidget {
  final String texto;
  const _Titulo(this.texto);

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Text(texto,
          style: tema.textTheme.titleSmall?.copyWith(
              color: tema.colorScheme.primary, fontWeight: FontWeight.w700)),
    );
  }
}

/// Persona conectada en la fila horizontal (como las "historias").
class _Conectado extends StatelessWidget {
  final String nombre;
  final VoidCallback alPulsar;
  const _Conectado({required this.nombre, required this.alPulsar});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: alPulsar,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 68,
        child: Column(
          children: [
            Stack(
              children: [
                Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration:
                      const BoxDecoration(gradient: degradado, shape: BoxShape.circle),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        shape: BoxShape.circle),
                    child: _Avatar(nombre: nombre, radio: 24),
                  ),
                ),
                const Positioned(right: 2, bottom: 2, child: _PuntoEnLinea()),
              ],
            ),
            const SizedBox(height: 6),
            Text(nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _PuntoEnLinea extends StatelessWidget {
  const _PuntoEnLinea();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: const Color(0xFF00C853),
        shape: BoxShape.circle,
        border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2),
      ),
    );
  }
}

/// Fila de una conversación: icono, nombre, último mensaje, hora y no leídos.
class _TarjetaConversacion extends StatelessWidget {
  final ServicioChat servicio;
  final String conversacion;
  final String titulo;
  final Widget icono;
  final bool enLinea;
  final VoidCallback alPulsar;

  const _TarjetaConversacion({
    required this.servicio,
    required this.conversacion,
    required this.titulo,
    required this.icono,
    required this.alPulsar,
    this.enLinea = false,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final lista = servicio.mensajesDe(conversacion);
    final ultimo = lista.isEmpty ? null : lista.last;
    final pendientes = servicio.noLeidosDe(conversacion);

    String resumen;
    if (ultimo == null) {
      resumen = esPrivada(conversacion) ? 'Chat privado' : 'Toca para entrar';
    } else if (ultimo.emisorId == servicio.nombre) {
      resumen = 'Tú: ${ultimo.texto}';
    } else if (esPrivada(conversacion)) {
      resumen = ultimo.texto;
    } else {
      resumen = '${ultimo.emisorId}: ${ultimo.texto}';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Material(
        color: tema.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: alPulsar,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Stack(
                  children: [
                    icono,
                    if (enLinea)
                      const Positioned(right: 0, bottom: 0, child: _PuntoEnLinea()),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (esPrivada(conversacion))
                            Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: Icon(Icons.lock_rounded,
                                  size: 14, color: tema.colorScheme.primary),
                            ),
                          Flexible(
                            child: Text(titulo,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 16)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(resumen,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: pendientes > 0
                                  ? tema.colorScheme.onSurface
                                  : tema.colorScheme.onSurfaceVariant,
                              fontWeight:
                                  pendientes > 0 ? FontWeight.w600 : FontWeight.normal)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (ultimo != null)
                      Text(_horaCorta(ultimo.enviadoEn),
                          style: TextStyle(
                              fontSize: 12,
                              color: pendientes > 0
                                  ? tema.colorScheme.primary
                                  : tema.colorScheme.onSurfaceVariant)),
                    const SizedBox(height: 6),
                    if (pendientes > 0) _Contador(numero: pendientes),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Contador extends StatelessWidget {
  final int numero;
  const _Contador({required this.numero});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 22),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(gradient: degradado, borderRadius: BorderRadius.circular(12)),
      child: Text(numero > 99 ? '99+' : '$numero',
          textAlign: TextAlign.center,
          style: const TextStyle(
              color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

// ===========================================================================
// PANTALLA 3: una conversación (sala general o chat privado)
// ===========================================================================

class PantallaConversacion extends StatefulWidget {
  final ServicioChat servicio;
  final String conversacionId;
  const PantallaConversacion(
      {super.key, required this.servicio, required this.conversacionId});

  @override
  State<PantallaConversacion> createState() => _PantallaConversacionState();
}

class _PantallaConversacionState extends State<PantallaConversacion> {
  final _texto = TextEditingController();
  final _scroll = ScrollController();
  int _vistos = 0;

  ServicioChat get _servicio => widget.servicio;
  bool get _privada => esPrivada(widget.conversacionId);

  @override
  void initState() {
    super.initState();
    _texto.addListener(() => setState(() {}));
    _servicio.addListener(_alCambiar);
    // Se avisa al servicio después del primer dibujado (no se puede notificar
    // a otros widgets mientras Flutter está construyendo esta pantalla).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _servicio.abrir(widget.conversacionId);
      _bajarAlFinal(animado: false);
    });
  }

  @override
  void dispose() {
    _servicio.removeListener(_alCambiar);
    _servicio.cerrar(widget.conversacionId);
    _texto.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Si llegan mensajes nuevos, bajamos al final.
  void _alCambiar() {
    final total = _servicio.mensajesDe(widget.conversacionId).length;
    if (total != _vistos) {
      _vistos = total;
      _bajarAlFinal();
    }
  }

  void _enviar() {
    final texto = _texto.text.trim();
    if (texto.isEmpty || _servicio.estado != EstadoConexion.conectado) return;
    _servicio.enviar(widget.conversacionId, texto);
    _texto.clear();
  }

  void _bajarAlFinal({bool animado = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final destino = _scroll.position.maxScrollExtent;
      if (animado) {
        _scroll.animateTo(destino,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      } else {
        _scroll.jumpTo(destino);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _servicio,
      builder: (context, _) {
        final tema = Theme.of(context);
        final mensajes = _servicio.mensajesDe(widget.conversacionId);
        final otro = _privada ? _servicio.otroDe(widget.conversacionId) : null;
        final conectado = _servicio.estado == EstadoConexion.conectado;

        return Scaffold(
          appBar: AppBar(
            foregroundColor: Colors.white,
            flexibleSpace:
                Container(decoration: const BoxDecoration(gradient: degradado)),
            titleSpacing: 0,
            title: Row(
              children: [
                otro != null
                    ? _Avatar(nombre: otro, radio: 20, conBorde: true)
                    : const CircleAvatar(
                        backgroundColor: Colors.white24,
                        child: Icon(Icons.tag_rounded, color: Colors.white)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(otro ?? 'General',
                          overflow: TextOverflow.ellipsis,
                          style:
                              const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                      if (otro == null || !conectado)
                        _IndicadorEstado(estado: _servicio.estado)
                      else
                        Row(
                          children: [
                            const Icon(Icons.lock_rounded, size: 12, color: Colors.white70),
                            const SizedBox(width: 4),
                            Text(
                              _servicio.estaConectado(otro)
                                  ? 'Chat privado · en línea'
                                  : 'Chat privado · desconectado',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.9)),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          body: Column(
            children: [
              if (!conectado) _AvisoConexion(estado: _servicio.estado),
              Expanded(
                child: Container(
                  color: tema.colorScheme.surfaceContainerLowest,
                  child: mensajes.isEmpty
                      ? _ChatVacio(conectado: conectado, privado: otro)
                      : Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 860),
                            child: ListView.builder(
                              controller: _scroll,
                              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                              itemCount: mensajes.length,
                              itemBuilder: (_, i) => _filaMensaje(mensajes, i),
                            ),
                          ),
                        ),
                ),
              ),
              _barraEscribir(tema, conectado, otro),
            ],
          ),
        );
      },
    );
  }

  /// Un mensaje, con separador de día y agrupando los seguidos del mismo autor.
  Widget _filaMensaje(List<Mensaje> mensajes, int i) {
    final m = mensajes[i];
    final anterior = i > 0 ? mensajes[i - 1] : null;
    final nuevoDia = anterior == null || !_mismoDia(anterior.enviadoEn, m.enviadoEn);
    final agrupado = !nuevoDia &&
        anterior != null &&
        anterior.emisorId == m.emisorId &&
        m.enviadoEn.difference(anterior.enviadoEn).inMinutes < 5;

    return Column(
      children: [
        if (nuevoDia) _SeparadorDia(fecha: m.enviadoEn),
        _Burbuja(
          mensaje: m,
          esMio: m.emisorId == _servicio.nombre,
          agrupado: agrupado,
          mostrarAutor: !_privada,
        ),
      ],
    );
  }

  Widget _barraEscribir(ThemeData tema, bool conectado, String? otro) {
    final puedeEnviar = conectado && _texto.text.trim().isNotEmpty;
    return Material(
      elevation: 8,
      color: tema.colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _texto,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: maxTexto,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _enviar(),
                      decoration: InputDecoration(
                        hintText: !conectado
                            ? 'Conectando…'
                            : otro != null
                                ? 'Mensaje privado para $otro'
                                : 'Escribe un mensaje',
                        counterText: '',
                        filled: true,
                        fillColor: tema.colorScheme.surfaceContainerHighest,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: puedeEnviar ? 1 : 0.4,
                    child: Container(
                      decoration: const BoxDecoration(
                          gradient: degradado, shape: BoxShape.circle),
                      child: IconButton(
                        onPressed: puedeEnviar ? _enviar : null,
                        icon: const Icon(Icons.send_rounded, color: Colors.white),
                        tooltip: 'Enviar',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// Piezas compartidas
// ===========================================================================

bool _mismoDia(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _dosCifras(int n) => n.toString().padLeft(2, '0');

String _hora(DateTime f) => '${_dosCifras(f.hour)}:${_dosCifras(f.minute)}';

/// En la lista de chats: la hora si es de hoy; si no, la fecha.
String _horaCorta(DateTime f) => _mismoDia(f, DateTime.now())
    ? _hora(f)
    : '${_dosCifras(f.day)}/${_dosCifras(f.month)}';

/// Color estable para cada nombre (el mismo nombre siempre tiene el mismo color).
Color _colorDe(String nombre) {
  const colores = [
    Color(0xFFE53935), Color(0xFFD81B60), Color(0xFF8E24AA), Color(0xFF5E35B1),
    Color(0xFF1E88E5), Color(0xFF00897B), Color(0xFF43A047), Color(0xFFF4511E),
    Color(0xFF6D4C41), Color(0xFF00ACC1), Color(0xFF3949AB),
  ];
  // Pequeña función hash: mezcla cada letra para que nombres parecidos
  // no acaben con el mismo color.
  var hash = 7;
  for (final letra in nombre.toLowerCase().codeUnits) {
    hash = (hash * 131 + letra) & 0x7fffffff;
  }
  return colores[hash % colores.length];
}

class _Avatar extends StatelessWidget {
  final String nombre;
  final double radio;
  final bool conBorde;
  const _Avatar({required this.nombre, this.radio = 16, this.conBorde = false});

  @override
  Widget build(BuildContext context) {
    final inicial = nombre.isEmpty ? '?' : nombre.characters.first.toUpperCase();
    final avatar = CircleAvatar(
      radius: radio,
      backgroundColor: _colorDe(nombre),
      child: Text(inicial,
          style: TextStyle(
              color: Colors.white, fontWeight: FontWeight.w700, fontSize: radio * 0.9)),
    );
    if (!conBorde) return avatar;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
      child: avatar,
    );
  }
}

class _Burbuja extends StatelessWidget {
  final Mensaje mensaje;
  final bool esMio;
  final bool agrupado;
  final bool mostrarAutor;
  const _Burbuja({
    required this.mensaje,
    required this.esMio,
    required this.agrupado,
    required this.mostrarAutor,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    const r = Radius.circular(20);
    const pico = Radius.circular(6);
    final colorTexto = esMio ? Colors.white : tema.colorScheme.onSurface;
    final conAvatar = !esMio && mostrarAutor;

    final burbuja = Container(
      constraints: BoxConstraints(
          maxWidth: min(MediaQuery.of(context).size.width * 0.72, 520.0)),
      padding: const EdgeInsets.fromLTRB(14, 9, 12, 7),
      decoration: BoxDecoration(
        gradient: esMio ? degradado : null,
        color: esMio ? null : tema.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.only(
          topLeft: !esMio && !agrupado ? pico : r,
          topRight: esMio && !agrupado ? pico : r,
          bottomLeft: r,
          bottomRight: r,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (conAvatar && !agrupado)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(mensaje.emisorId,
                  style: TextStyle(
                      color: _colorDe(mensaje.emisorId),
                      fontWeight: FontWeight.w700,
                      fontSize: 13)),
            ),
          Text(mensaje.texto, style: TextStyle(color: colorTexto, fontSize: 15.5)),
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.bottomRight,
            child: Text(_hora(mensaje.enviadoEn),
                style: TextStyle(color: colorTexto.withValues(alpha: 0.7), fontSize: 11)),
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.only(top: agrupado ? 2 : 10),
      child: Row(
        mainAxisAlignment: esMio ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (conAvatar)
            SizedBox(
              width: 40,
              child: agrupado
                  ? null
                  : Align(
                      alignment: Alignment.topLeft,
                      child: _Avatar(nombre: mensaje.emisorId)),
            ),
          Flexible(child: burbuja),
        ],
      ),
    );
  }
}

class _SeparadorDia extends StatelessWidget {
  final DateTime fecha;
  const _SeparadorDia({required this.fecha});

  String _texto() {
    final hoy = DateTime.now();
    if (_mismoDia(fecha, hoy)) return 'Hoy';
    if (_mismoDia(fecha, hoy.subtract(const Duration(days: 1)))) return 'Ayer';
    return '${_dosCifras(fecha.day)}/${_dosCifras(fecha.month)}/${fecha.year}';
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: tema.colorScheme.secondaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(_texto(),
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: tema.colorScheme.onSecondaryContainer)),
        ),
      ),
    );
  }
}

class _IndicadorEstado extends StatelessWidget {
  final EstadoConexion estado;
  const _IndicadorEstado({required this.estado});

  @override
  Widget build(BuildContext context) {
    final (Color color, String texto) = switch (estado) {
      EstadoConexion.conectado => (const Color(0xFF69F0AE), 'En línea'),
      EstadoConexion.conectando => (const Color(0xFFFFD740), 'Conectando…'),
      EstadoConexion.reconectando => (const Color(0xFFFF8A80), 'Reconectando…'),
    };
    return Row(
      children: [
        Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(texto,
            style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.9))),
      ],
    );
  }
}

/// Franja que explica por qué tarda: el servidor gratuito de Render se duerme.
class _AvisoConexion extends StatelessWidget {
  final EstadoConexion estado;
  const _AvisoConexion({required this.estado});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Container(
      width: double.infinity,
      color: tema.colorScheme.tertiaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: tema.colorScheme.onTertiaryContainer),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              estado == EstadoConexion.conectando
                  ? 'Conectando con el servidor… Si estaba dormido puede tardar hasta un minuto.'
                  : 'Se ha perdido la conexión. Reintentando…',
              style: TextStyle(fontSize: 13, color: tema.colorScheme.onTertiaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatVacio extends StatelessWidget {
  final bool conectado;
  final String? privado;
  const _ChatVacio({required this.conectado, this.privado});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final String titulo;
    final String texto;
    if (!conectado) {
      titulo = 'Cargando mensajes…';
      texto = 'Un momento, por favor.';
    } else if (privado != null) {
      titulo = 'Chat privado con $privado';
      texto = 'Solo vosotros dos podéis leer estos mensajes.';
    } else {
      titulo = 'Aún no hay mensajes';
      texto = '¡Escribe el primero!';
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(privado != null ? Icons.lock_outline_rounded : Icons.chat_bubble_outline_rounded,
                size: 64, color: tema.colorScheme.primary.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text(titulo, style: tema.textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(texto,
                textAlign: TextAlign.center,
                style: tema.textTheme.bodyMedium
                    ?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
