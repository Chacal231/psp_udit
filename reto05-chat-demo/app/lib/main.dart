import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Dirección del servidor. Se elige al compilar:
///   flutter build apk --release --dart-define=SERVIDOR=wss://mi-servidor.onrender.com
/// Si no se indica, se usa el servidor local visto desde el emulador de Android
/// (10.0.2.2 es "el PC" para el emulador).
const String servidor =
    String.fromEnvironment('SERVIDOR', defaultValue: 'ws://10.0.2.2:8080');

/// Conversación común del chat (la misma que usan la página HTML y la consola).
const String conversacion = 'con-general';

void main() => runApp(const UditChatApp());

class UditChatApp extends StatelessWidget {
  const UditChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UDIT Chat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: const PantallaNombre(),
    );
  }
}

// ---------------------------------------------------------------------------
// PANTALLA 1: el usuario escribe su nombre
// ---------------------------------------------------------------------------

class PantallaNombre extends StatefulWidget {
  const PantallaNombre({super.key});

  @override
  State<PantallaNombre> createState() => _PantallaNombreState();
}

class _PantallaNombreState extends State<PantallaNombre> {
  final _nombre = TextEditingController();

  void _entrar() {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PantallaChat(nombre: nombre)),
    );
  }

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('UDIT Chat')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('¿Cómo te llamas?', style: TextStyle(fontSize: 22)),
            const SizedBox(height: 16),
            TextField(
              controller: _nombre,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Tu nombre',
              ),
              onSubmitted: (_) => _entrar(),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _entrar, child: const Text('Entrar al chat')),
            const SizedBox(height: 24),
            Text('Servidor: $servidor',
                style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// PANTALLA 2: el chat
// ---------------------------------------------------------------------------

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

class PantallaChat extends StatefulWidget {
  final String nombre;
  const PantallaChat({super.key, required this.nombre});

  @override
  State<PantallaChat> createState() => _PantallaChatState();
}

class _PantallaChatState extends State<PantallaChat> {
  late final WebSocketChannel _canal;
  final List<Mensaje> _mensajes = [];
  final _texto = TextEditingController();
  final _scroll = ScrollController();
  String _estado = 'Conectando...';

  @override
  void initState() {
    super.initState();
    // Al abrir la pantalla: abrimos la conexión y nos unimos (lo primero, siempre).
    _canal = WebSocketChannel.connect(Uri.parse(servidor));
    _canal.stream.listen(
      _alRecibir,
      onError: (_) => setState(() => _estado = 'Error de conexión'),
      onDone: () => setState(() => _estado = 'Desconectado'),
    );
    _enviarJson({
      'evento': 'UNIRSE',
      'conversacionId': conversacion,
      'usuarioId': widget.nombre,
    });
  }

  @override
  void dispose() {
    // Al cerrar la pantalla: cerramos la conexión (el servidor nos saca del chat).
    _canal.sink.close();
    _texto.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _enviarJson(Map<String, dynamic> datos) {
    _canal.sink.add(jsonEncode(datos));
  }

  /// Cada evento que llega del servidor: miramos el "sobre" (evento) y decidimos.
  /// Es el mismo patrón que el switch de SesionCliente, visto desde el otro lado.
  void _alRecibir(dynamic linea) {
    final datos = jsonDecode(linea as String) as Map<String, dynamic>;
    setState(() {
      switch (datos['evento']) {
        case 'HISTORIAL':
          _mensajes
            ..clear()
            ..addAll((datos['mensajes'] as List)
                .map((m) => Mensaje.desdeJson(m as Map<String, dynamic>)));
        case 'UNIDO':
          _estado = 'En ${datos['conversacionId']}';
        case 'MENSAJE':
          _mensajes.add(Mensaje.desdeJson(datos['mensaje'] as Map<String, dynamic>));
        case 'ERROR':
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${datos['codigo']}: ${datos['mensaje']}')),
          );
      }
    });
    _bajarAlFinal();
  }

  void _enviar() {
    final texto = _texto.text.trim();
    if (texto.isEmpty) return;
    // Solo conversación y texto: id, emisor y fecha los pone el SERVIDOR.
    _enviarJson({'evento': 'ENVIAR', 'conversacionId': conversacion, 'texto': texto});
    _texto.clear();
  }

  void _bajarAlFinal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  String _hora(DateTime fecha) =>
      '${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Chat · ${widget.nombre}'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(20),
          child: Text(_estado, style: const TextStyle(fontSize: 12)),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(12),
              itemCount: _mensajes.length,
              itemBuilder: (_, i) {
                final m = _mensajes[i];
                final esMio = m.emisorId == widget.nombre;
                return Align(
                  alignment: esMio ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(10),
                    constraints: const BoxConstraints(maxWidth: 280),
                    decoration: BoxDecoration(
                      color: esMio ? Colors.indigo.shade100 : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!esMio)
                          Text(m.emisorId,
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text(m.texto),
                        Align(
                          alignment: Alignment.bottomRight,
                          child: Text(_hora(m.enviadoEn),
                              style: const TextStyle(fontSize: 11, color: Colors.black54)),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _texto,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        hintText: 'Escribe un mensaje',
                      ),
                      onSubmitted: (_) => _enviar(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(onPressed: _enviar, icon: const Icon(Icons.send)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
