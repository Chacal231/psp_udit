import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Dirección del servidor. Se elige al compilar, sin tocar el código:
///   flutter build apk --release --dart-define=SERVIDOR=wss://udit-chat-daniel.onrender.com
/// Si no se indica, se usa el servidor de Render.
const String servidor = String.fromEnvironment(
  'SERVIDOR',
  defaultValue: 'wss://udit-chat-daniel.onrender.com',
);

/// Conversación común (la misma que usan la página HTML y la consola).
const String conversacion = 'con-general';

/// Límite de texto que acepta el servidor (Protocolo.MAX_TEXTO).
const int maxTexto = 1000;

// Colores de la marca de la app.
const Color indigo = Color(0xFF3F51B5);
const Color violeta = Color(0xFF7C4DFF);
const LinearGradient degradado = LinearGradient(
  colors: [indigo, violeta],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

void main() => runApp(const UditChatApp());

class UditChatApp extends StatelessWidget {
  const UditChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UDIT Chat',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: indigo,
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: indigo,
        brightness: Brightness.dark,
      ),
      home: const PantallaNombre(),
    );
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
    _nombre.addListener(() => setState(() {})); // activa/desactiva el botón
  }

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  void _entrar() {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PantallaChat(nombre: nombre)),
    );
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
                    // Logo
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.5), width: 2),
                      ),
                      child: const Icon(Icons.forum_rounded,
                          size: 48, color: Colors.white),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'UDIT Chat',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Chat en tiempo real · PSP 2.º DAM',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 15),
                    ),
                    const SizedBox(height: 32),

                    // Tarjeta con el nombre
                    Card(
                      elevation: 8,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24)),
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
                              maxLength: 20,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.go,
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
                          child: Text(
                            servidor.replaceFirst('wss://', ''),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 12),
                          ),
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
// PANTALLA 2: el chat
// ===========================================================================

/// Un mensaje tal como lo manda el servidor (los campos de Mensaje.java).
class Mensaje {
  final String id;
  final String emisorId;
  final String texto;
  final DateTime enviadoEn;

  Mensaje(this.id, this.emisorId, this.texto, this.enviadoEn);

  factory Mensaje.desdeJson(Map<String, dynamic> json) => Mensaje(
        json['id'] as String,
        json['emisorId'] as String,
        json['texto'] as String,
        DateTime.parse(json['enviadoEn'] as String).toLocal(),
      );
}

enum EstadoConexion { conectando, conectado, reconectando }

class PantallaChat extends StatefulWidget {
  final String nombre;
  const PantallaChat({super.key, required this.nombre});

  @override
  State<PantallaChat> createState() => _PantallaChatState();
}

class _PantallaChatState extends State<PantallaChat> {
  WebSocketChannel? _canal;
  StreamSubscription<dynamic>? _suscripcion;
  Timer? _reintento;
  Timer? _vigilante;
  int _intentos = 0;
  bool _yaConectado = false;
  bool _cerrando = false;
  EstadoConexion _estado = EstadoConexion.conectando;

  final List<Mensaje> _mensajes = [];
  final _texto = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _texto.addListener(() => setState(() {}));
    _conectar();
  }

  @override
  void dispose() {
    // Al salir de la pantalla cerramos la conexión: el servidor nos saca del chat.
    _cerrando = true;
    _reintento?.cancel();
    _vigilante?.cancel();
    _suscripcion?.cancel();
    _canal?.sink.close();
    _texto.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- conexión

  /// Abre el WebSocket y, en cuanto está listo, envía UNIRSE (siempre lo primero).
  Future<void> _conectar() async {
    if (_cerrando) return;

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
    // (ni conecta ni da error). Si en 12 s no nos ha confirmado UNIDO, cortamos
    // y volvemos a intentarlo.
    _vigilante?.cancel();
    _vigilante = Timer(const Duration(seconds: 12), () {
      if (_canal == canal && _estado != EstadoConexion.conectado) {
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
    if (!mounted || _canal != canal) return;

    _enviarJson({
      'evento': 'UNIRSE',
      'conversacionId': conversacion,
      'usuarioId': widget.nombre,
    });
  }

  /// Si se corta la conexión (o el servidor de Render estaba dormido),
  /// lo volvemos a intentar solos, esperando cada vez un poco más.
  void _alCaerse(WebSocketChannel canal) {
    if (_cerrando || !mounted || _canal != canal) return;
    _canal = null;
    _vigilante?.cancel();
    _intentos++;
    // Si nunca hemos llegado a entrar, seguimos "conectando" (el servidor se está despertando).
    setState(() => _estado =
        _yaConectado ? EstadoConexion.reconectando : EstadoConexion.conectando);
    _reintento?.cancel();
    final espera = _yaConectado ? min(2 * _intentos, 10) : 3;
    _reintento = Timer(Duration(seconds: espera), _conectar);
  }

  void _enviarJson(Map<String, dynamic> datos) {
    _canal?.sink.add(jsonEncode(datos));
  }

  /// Cada evento que llega del servidor: miramos el "sobre" (evento) y decidimos.
  /// Es el mismo switch que SesionCliente, visto desde el otro lado.
  void _alRecibir(dynamic linea) {
    final Map<String, dynamic> datos;
    try {
      datos = jsonDecode(linea as String) as Map<String, dynamic>;
    } catch (_) {
      return; // algo que no es JSON: lo ignoramos
    }

    setState(() {
      switch (datos['evento']) {
        case 'HISTORIAL':
          // Al (re)conectar el servidor manda los últimos mensajes: sustituyen a los que había.
          _mensajes
            ..clear()
            ..addAll((datos['mensajes'] as List).map(
                (m) => Mensaje.desdeJson(m as Map<String, dynamic>)));
        case 'UNIDO':
          _vigilante?.cancel();
          _estado = EstadoConexion.conectado;
          _yaConectado = true;
          _intentos = 0;
        case 'MENSAJE':
          {
            final nuevo =
                Mensaje.desdeJson(datos['mensaje'] as Map<String, dynamic>);
            if (!_mensajes.any((m) => m.id == nuevo.id)) _mensajes.add(nuevo);
          }
        case 'ERROR':
          _avisar('${datos['mensaje']}');
      }
    });
    _bajarAlFinal();
  }

  void _enviar() {
    final texto = _texto.text.trim();
    if (texto.isEmpty || _estado != EstadoConexion.conectado) return;
    // Solo conversación y texto: id, emisor y fecha los pone el SERVIDOR.
    _enviarJson({'evento': 'ENVIAR', 'conversacionId': conversacion, 'texto': texto});
    _texto.clear();
  }

  void _avisar(String texto) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(texto), behavior: SnackBarBehavior.floating),
    );
  }

  void _bajarAlFinal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // --------------------------------------------------------------- pantalla

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        foregroundColor: Colors.white,
        flexibleSpace: Container(decoration: const BoxDecoration(gradient: degradado)),
        titleSpacing: 0,
        title: Row(
          children: [
            const CircleAvatar(
              backgroundColor: Colors.white24,
              child: Icon(Icons.tag_rounded, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('General',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                  _IndicadorEstado(estado: _estado),
                ],
              ),
            ),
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
          if (_estado != EstadoConexion.conectado) _AvisoConexion(estado: _estado),
          Expanded(
            child: Container(
              color: tema.colorScheme.surfaceContainerLowest,
              child: _mensajes.isEmpty
                  ? _ChatVacio(conectado: _estado == EstadoConexion.conectado)
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                      itemCount: _mensajes.length,
                      itemBuilder: (_, i) => _filaMensaje(i),
                    ),
            ),
          ),
          _barraEscribir(tema),
        ],
      ),
    );
  }

  /// Un mensaje, con separador de día y agrupando los seguidos del mismo autor.
  Widget _filaMensaje(int i) {
    final m = _mensajes[i];
    final anterior = i > 0 ? _mensajes[i - 1] : null;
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
          esMio: m.emisorId == widget.nombre,
          agrupado: agrupado,
        ),
      ],
    );
  }

  Widget _barraEscribir(ThemeData tema) {
    final puedeEnviar =
        _estado == EstadoConexion.conectado && _texto.text.trim().isNotEmpty;
    return Material(
      elevation: 8,
      color: tema.colorScheme.surface,
      child: SafeArea(
        top: false,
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
                    hintText: _estado == EstadoConexion.conectado
                        ? 'Escribe un mensaje'
                        : 'Conectando…',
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
                  decoration:
                      const BoxDecoration(gradient: degradado, shape: BoxShape.circle),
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
    );
  }
}

// ===========================================================================
// Piezas de la pantalla de chat
// ===========================================================================

bool _mismoDia(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _dosCifras(int n) => n.toString().padLeft(2, '0');

String _hora(DateTime f) => '${_dosCifras(f.hour)}:${_dosCifras(f.minute)}';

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
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: radio * 0.9)),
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
  const _Burbuja({required this.mensaje, required this.esMio, required this.agrupado});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    const r = Radius.circular(20);
    const pico = Radius.circular(6);
    final colorTexto = esMio ? Colors.white : tema.colorScheme.onSurface;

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
          if (!esMio && !agrupado)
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
            child: Text(
              _hora(mensaje.enviadoEn),
              style: TextStyle(
                  color: colorTexto.withValues(alpha: 0.7), fontSize: 11),
            ),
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
          if (!esMio)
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
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(texto,
            style: TextStyle(
                fontSize: 12, color: Colors.white.withValues(alpha: 0.9))),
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
              style: TextStyle(
                  fontSize: 13, color: tema.colorScheme.onTertiaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatVacio extends StatelessWidget {
  final bool conectado;
  const _ChatVacio({required this.conectado});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.chat_bubble_outline_rounded,
                size: 64, color: tema.colorScheme.primary.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text(
              conectado ? 'Aún no hay mensajes' : 'Cargando mensajes…',
              style: tema.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              conectado ? '¡Escribe el primero!' : 'Un momento, por favor.',
              style: tema.textTheme.bodyMedium
                  ?.copyWith(color: tema.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
