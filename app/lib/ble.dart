// Conexión Bluetooth (BLE) con el árbol y estado compartido de la app.
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'datos.dart';

// Mismos UUID que el programa de la ESP32 (arbol_ble.ino)
final Guid uuidServicio = Guid('c0de0001-4152-424f-8000-000000000001');
final Guid uuidOrdenes = Guid('c0de0002-4152-424f-8000-000000000001');
final Guid uuidOta = Guid('c0de0003-4152-424f-8000-000000000001');
final Guid uuidInfo = Guid('c0de0004-4152-424f-8000-000000000001');

// ---------- Datos de la tira (cámbialos aquí si tu árbol es distinto) ----------
const int numeroDeLeds = 81; //    LEDs de la tira sin contar el P0 (si hay más de 81, repiten la secuencia)
const bool primerLedTraductor = false; // true si pusiste el P0 con el diodo 1N4148
const int limiteCorrienteMA = 900; //   corriente máxima de las luces

enum Estado { desconectado, buscando, conectando, conectado }

class Arbol extends ChangeNotifier {
  Arbol._();
  static final Arbol i = Arbol._();

  // ---------- Conexión ----------
  Estado estado = Estado.desconectado;
  bool get conectado => estado == Estado.conectado;
  BluetoothDevice? _dispositivo;
  BluetoothCharacteristic? _chOrdenes, _chOta;
  StreamSubscription? _subConexion, _subScan;
  bool _olvidado = false;
  Timer? _reintento;
  String version = '—';

  // ---------- Luces ----------
  static const colores7 = [0xff2a2a, 0x2f7bff, 0xffffff, 0xffd23f, 0xff8a1f, 0x22d36b, 0xb44dff];
  List<int> focosColor = [for (int k = 0; k < 81; k++) k == 80 ? 0xffd23f : colores7[(k * 3) % 7]];
  int color = 0xff2a2a; // color con el que se pinta
  int idxColor = 0; // cuadro de color elegido (-1 = de la barra arcoíris)
  int hue = 0;
  int herramienta = 0; // 0 un foco, 1 fila, 2 piso, 3 todo
  bool lucesOn = true;
  int modo = 0; // 0 fijo, 1 parpadeo, 2 secuencia
  int brillo = 60; // 10..100 %

  // ---------- Movimiento ----------
  int mov = 0; // 0 a mano, 1 vaivén, 2 baile, 3 mirar
  int angulo = 90; // a mano: 55..125
  int velMov = 170; // 50..300 %
  int giroMax = 30; // 10..35 °
  int corrCentro = 0; // -15..15 °

  // Filas del árbol (focos a la misma altura)
  late final List<List<int>> filas = _hacerFilas();
  late final List<int> filaDe = List.filled(81, 0);
  List<List<int>> _hacerFilas() {
    final orden = [for (int k = 0; k < 80; k++) k]..sort((a, b) => focos[a][2].compareTo(focos[b][2]));
    final f = <List<int>>[];
    double ult = -99;
    for (final k in orden) {
      if (focos[k][2] - ult > 2) f.add([]);
      f.last.add(k);
      ult = focos[k][2];
    }
    f.add([80]);
    return f;
  }

  SharedPreferences? _prefs;
  Timer? _guardarTimer;

  Future<void> iniciar() async {
    for (int r = 0; r < filas.length; r++) {
      for (final k in filas[r]) {
        filaDe[k] = r;
      }
    }
    final p = await SharedPreferences.getInstance();
    _prefs = p;
    final guardados = p.getStringList('focos');
    if (guardados != null && guardados.length == 81) focosColor = [for (final h in guardados) int.parse(h, radix: 16)];
    color = p.getInt('color') ?? color;
    idxColor = p.getInt('idxColor') ?? idxColor;
    hue = p.getInt('hue') ?? hue;
    lucesOn = p.getBool('lucesOn') ?? lucesOn;
    modo = p.getInt('modo') ?? modo;
    brillo = p.getInt('brillo') ?? brillo;
    mov = p.getInt('mov') ?? mov;
    angulo = p.getInt('angulo') ?? angulo;
    velMov = p.getInt('velMov') ?? velMov;
    giroMax = p.getInt('giroMax') ?? giroMax;
    corrCentro = p.getInt('corrCentro') ?? corrCentro;
    notifyListeners();
    await conectar();
  }

  void _guardar() {
    _guardarTimer?.cancel();
    _guardarTimer = Timer(const Duration(milliseconds: 600), () {
      final p = _prefs;
      if (p == null) return;
      p.setStringList('focos', [for (final c in focosColor) c.toRadixString(16)]);
      p.setInt('color', color);
      p.setInt('idxColor', idxColor);
      p.setInt('hue', hue);
      p.setBool('lucesOn', lucesOn);
      p.setInt('modo', modo);
      p.setInt('brillo', brillo);
      p.setInt('mov', mov);
      p.setInt('angulo', angulo);
      p.setInt('velMov', velMov);
      p.setInt('giroMax', giroMax);
      p.setInt('corrCentro', corrCentro);
    });
  }

  void _cambiar(Estado e) {
    estado = e;
    notifyListeners();
  }

  // =====================================================================
  //  CONECTAR
  // =====================================================================
  Future<bool> _permisos() async {
    final r = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
    final scan = r[Permission.bluetoothScan];
    final con = r[Permission.bluetoothConnect];
    // En Android 11 o menos los permisos de Bluetooth no existen y salen como concedidos o restringidos.
    return (scan == null || scan.isGranted || scan.isRestricted || scan.isLimited) &&
        (con == null || con.isGranted || con.isRestricted || con.isLimited);
  }

  Future<void> conectar() async {
    if (estado == Estado.buscando || estado == Estado.conectando || conectado) return;
    _olvidado = false;
    _reintento?.cancel();
    if (!await _permisos()) return;
    try {
      if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
        await FlutterBluePlus.turnOn();
      }
    } catch (_) {}

    _cambiar(Estado.buscando);
    final completer = Completer<BluetoothDevice?>();
    await _subScan?.cancel();
    _subScan = FlutterBluePlus.scanResults.listen((lista) {
      for (final r in lista) {
        if (!completer.isCompleted) completer.complete(r.device);
      }
    });
    try {
      await FlutterBluePlus.startScan(withServices: [uuidServicio], timeout: const Duration(seconds: 8));
    } catch (_) {}
    final encontrado = await completer.future.timeout(const Duration(seconds: 9), onTimeout: () => null);
    await _subScan?.cancel();
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}

    if (encontrado == null) {
      _cambiar(Estado.desconectado);
      _programarReintento();
      return;
    }
    await _conectarA(encontrado);
  }

  Future<void> _conectarA(BluetoothDevice d) async {
    _cambiar(Estado.conectando);
    try {
      await d.connect(timeout: const Duration(seconds: 10), autoConnect: false);
      try {
        await d.requestMtu(247);
      } catch (_) {}
      final servicios = await d.discoverServices();
      _chOrdenes = null;
      _chOta = null;
      BluetoothCharacteristic? chInfo;
      for (final s in servicios) {
        if (s.uuid != uuidServicio) continue;
        for (final c in s.characteristics) {
          if (c.uuid == uuidOrdenes) _chOrdenes = c;
          if (c.uuid == uuidOta) _chOta = c;
          if (c.uuid == uuidInfo) chInfo = c;
        }
      }
      if (_chOrdenes == null) throw Exception('No es el árbol');
      _dispositivo = d;
      try {
        if (chInfo != null) version = String.fromCharCodes(await chInfo.read());
      } catch (_) {}
      await _subConexion?.cancel();
      _subConexion = d.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected) {
          _chOrdenes = null;
          _chOta = null;
          _cambiar(Estado.desconectado);
          _programarReintento();
        }
      });
      _cambiar(Estado.conectado);
      enviarTodo();
    } catch (_) {
      try {
        await d.disconnect();
      } catch (_) {}
      _cambiar(Estado.desconectado);
      _programarReintento();
    }
  }

  void _programarReintento() {
    if (_olvidado) return;
    _reintento?.cancel();
    _reintento = Timer(const Duration(seconds: 6), conectar);
  }

  Future<void> olvidar() async {
    _olvidado = true;
    _reintento?.cancel();
    await _subConexion?.cancel();
    try {
      await _dispositivo?.disconnect();
    } catch (_) {}
    _dispositivo = null;
    _chOrdenes = null;
    _chOta = null;
    _cambiar(Estado.desconectado);
  }

  // =====================================================================
  //  ENVIAR ÓRDENES (una a la vez; si se juntan, se manda la más nueva de cada tipo)
  // =====================================================================
  final Map<int, List<int>> _pendientes = {};
  bool _enviando = false;

  void _enviar(List<int> bytes) {
    if (_chOrdenes == null) return;
    // Los trozos de colores ('K') se distinguen por el foco donde empiezan.
    final clave = bytes[0] * 256 + (bytes[0] == 75 ? bytes[1] : 0);
    _pendientes.remove(clave);
    _pendientes[clave] = bytes;
    _vaciar();
  }

  Future<void> _vaciar() async {
    if (_enviando) return;
    _enviando = true;
    while (_pendientes.isNotEmpty && _chOrdenes != null) {
      final k = _pendientes.keys.first;
      final b = _pendientes.remove(k)!;
      try {
        await _chOrdenes!.write(b, withoutResponse: true);
      } catch (_) {}
    }
    _enviando = false;
  }

  void enviarTodo() {
    _enviarAjustes();
    _enviarLuces();
    _enviarColores();
    if (mov > 0) {
      _enviar([86, mov]); // 'V'
    } else {
      _enviar([86, 0]);
      _enviar([83, angulo]); // 'S'
    }
  }

  // ---------- Colores de los focos: 'K', primer foco, R G B, R G B… ----------
  void _enviarColores() {
    int mtu = 23;
    try {
      mtu = _dispositivo?.mtuNow ?? 23;
    } catch (_) {}
    final porTrozo = ((mtu - 5) ~/ 3).clamp(1, 81).toInt();
    for (int i0 = 0; i0 < 81; i0 += porTrozo) {
      final b = <int>[75, i0];
      for (int k = i0; k < math.min(81, i0 + porTrozo); k++) {
        final c = focosColor[k];
        b.addAll([(c >> 16) & 255, (c >> 8) & 255, c & 255]);
      }
      _enviar(b);
    }
  }

  void _enviarLuces() => _enviar([76, modo, brillo, lucesOn ? 1 : 0]); // 'L'

  void _enviarAjustes() => _enviar([
        65, // 'A'
        (velMov ~/ 2).clamp(25, 150).toInt(),
        giroMax,
        corrCentro & 0xFF,
        limiteCorrienteMA ~/ 10,
        numeroDeLeds,
        primerLedTraductor ? 1 : 0,
      ]);

  // =====================================================================
  //  LUCES
  // =====================================================================
  List<int> focosDe(int k) {
    if (herramienta == 0) return [k];
    if (herramienta == 1) return filas[filaDe[k]];
    int piso(int j) => j < 50 ? 0 : j < 70 ? 1 : j < 80 ? 2 : 3;
    if (herramienta == 2) return [for (int j = 0; j < 81; j++) if (piso(j) == piso(k)) j];
    return [for (int j = 0; j < 81; j++) j];
  }

  /// Pinta el foco tocado (o su fila, piso o todo el árbol) con el color elegido.
  void pintar(int k, {bool soloUno = false}) {
    if (modo == 2) {
      modo = 0; // al pintar se regresa a "Fijo" para ver lo que se pinta
      _enviarLuces();
    }
    for (final j in soloUno ? [k] : focosDe(k)) {
      focosColor[j] = color;
    }
    _guardar();
    notifyListeners();
    _enviarColores();
  }

  void ponerHerramienta(int h) {
    herramienta = h;
    notifyListeners();
  }

  void ponerColor(int c, int idx) {
    color = c;
    idxColor = idx;
    if (modo == 2) {
      modo = 0;
      _enviarLuces();
    }
    _guardar();
    notifyListeners();
  }

  void ponerHue(int h) {
    hue = h;
    ponerColor(hueARgb(h), -1);
  }

  static int hueARgb(int h) {
    int f(int n) {
      final double k = (n + h / 30) % 12;
      final double v = 0.5 - 0.5 * math.max(-1.0, math.min(math.min(k - 3, 9 - k), 1.0));
      return (255 * v).round();
    }

    return (f(0) << 16) | (f(8) << 8) | f(4);
  }

  void ponerLucesOn(bool v) {
    lucesOn = v;
    _guardar();
    notifyListeners();
    _enviarLuces();
  }

  void ponerModo(int m) {
    modo = m;
    lucesOn = true;
    _guardar();
    notifyListeners();
    _enviarLuces();
  }

  void ponerBrillo(int b) {
    brillo = b;
    _guardar();
    notifyListeners();
    _enviarLuces();
  }

  // =====================================================================
  //  MOVIMIENTO
  // =====================================================================
  void girar(int delta) {
    angulo = ((mov > 0 ? 90 : angulo) + delta).clamp(55, 125).toInt();
    mov = 0;
    _guardar();
    notifyListeners();
    _enviar([83, angulo]);
  }

  void centrar() {
    angulo = 90;
    mov = 0;
    _guardar();
    notifyListeners();
    _enviar([83, 90]);
  }

  void ponerMov(int m) {
    mov = (m == mov) ? 0 : m; // tocar el mismo botón lo detiene
    if (mov == 0) angulo = 90;
    _guardar();
    notifyListeners();
    _enviar([86, mov]);
  }

  void ponerVelMov(int v) {
    velMov = v;
    _guardar();
    notifyListeners();
    _enviarAjustes();
  }

  void ponerGiroMax(int v) {
    giroMax = v;
    _guardar();
    notifyListeners();
    _enviarAjustes();
  }

  void ponerCorrCentro(int v) {
    corrCentro = v;
    _guardar();
    notifyListeners();
    _enviarAjustes();
  }

  // =====================================================================
  //  ACTUALIZAR EL PROGRAMA DEL ÁRBOL (archivo .bin) POR BLUETOOTH
  // =====================================================================
  Future<void> actualizar(Uint8List bin, void Function(double avance, String texto) aviso) async {
    final ch = _chOta;
    final d = _dispositivo;
    if (ch == null || d == null) throw Exception('El árbol no está conectado');

    final respuestas = StreamController<String>.broadcast();
    await ch.setNotifyValue(true);
    final sub = ch.onValueReceived.listen((v) => respuestas.add(String.fromCharCodes(v)));
    Future<String> esperar(Duration t) => respuestas.stream.first.timeout(t, onTimeout: () => 'TIEMPO');

    try {
      aviso(0, 'Preparando…');
      final n = bin.length;
      final r1 = esperar(const Duration(seconds: 15));
      await ch.write([66, n & 0xFF, (n >> 8) & 0xFF, (n >> 16) & 0xFF, (n >> 24) & 0xFF]); // 'B'
      if (await r1 != 'OK') throw Exception('El árbol no aceptó la actualización');

      int mtu = 23;
      try {
        mtu = d.mtuNow;
      } catch (_) {}
      final int trozo = (mtu - 4).clamp(20, 240).toInt();
      for (int pos = 0; pos < n; pos += trozo) {
        final fin = (pos + trozo < n) ? pos + trozo : n;
        await ch.write([68, ...bin.sublist(pos, fin)]); // 'D'
        if ((pos ~/ trozo) % 20 == 0) aviso(pos / n, 'Enviando ${(pos * 100 / n).round()} %');
      }
      aviso(1, 'Terminando…');
      final r2 = esperar(const Duration(seconds: 20));
      await ch.write([69]); // 'E'
      if (await r2 != 'DONE') throw Exception('La actualización falló');
      aviso(1, '¡Listo! El árbol se reinicia.');
    } finally {
      await sub.cancel();
      await respuestas.close();
    }
  }
}
