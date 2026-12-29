// Las tres pantallas de la app, copiadas del diseño (lienzo de 390 x 844).
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'arbol_pintor.dart';
import 'ble.dart';
import 'datos.dart';
import 'widgets.dart';

// =====================================================================
//  CONTROL
// =====================================================================
class PantallaControl extends StatefulWidget {
  const PantallaControl({super.key});
  @override
  State<PantallaControl> createState() => _PantallaControlState();
}

class _PantallaControlState extends State<PantallaControl> with SingleTickerProviderStateMixin {
  static const colores = [
    ['rojo', 0xFF2A2A],
    ['naranja', 0xFF8A1F],
    ['amarillo', 0xFFD23F],
    ['verde', 0x22D36B],
    ['cian', 0x2FE0FF],
    ['azul', 0x2F7BFF],
    ['morado', 0xB44DFF],
    ['blanco', 0xFFFFFF],
  ];
  static const modos = ['FIJO', 'PARPADEO', 'SECUENCIA'];
  static const movs = ['VAIVÉN', 'BAILE', 'MIRAR'];
  static const herramientas = ['1 FOCO', 'FILA', 'PISO', 'TODO'];

  // Movimientos (igual que en la ESP32): ángulo en escala de ±35°, ms para llegar, ms de pausa
  static const pasos = [
    <List<int>>[],
    [[35, 1400, 400], [-35, 2200, 400], [0, 1200, 300]],
    [[-25, 600, 150], [25, 900, 150], [0, 500, 100], [-12, 220, 0], [12, 300, 0], [-12, 300, 0], [12, 300, 0], [0, 220, 600]],
    [[0, 300, 800], [-35, 1300, 1500], [35, 2400, 1500], [0, 1300, 1000]],
  ];

  late final Ticker _ticker = createTicker(_cuadro);
  final _reloj = Stopwatch()..start();
  late final List<List<int>> _seq = [
    for (final h in secuencia) [for (int k = 0; k < 81; k++) int.parse(h.substring(k * 6, k * 6 + 6), radix: 16)]
  ];

  double _ang = 90; // ángulo que se ve en la pantalla
  double _vista = 0; // giro extra al arrastrar
  int _movVisto = 0, _paso = 0, _tPaso = 0, _t0Modo = 0, _modoVisto = 0;
  double _desde = 0;
  int? _ultimoPintado;
  double? _arrastreX;
  double _vistaInicio = 0;

  int get _ms => _reloj.elapsedMilliseconds;

  @override
  void initState() {
    super.initState();
    Arbol.i.addListener(_cambio);
    _cambio();
  }

  @override
  void dispose() {
    Arbol.i.removeListener(_cambio);
    _ticker.stop();
    _ticker.dispose();
    super.dispose();
  }

  void _cambio() {
    final a = Arbol.i;
    if (a.mov != _movVisto) {
      _movVisto = a.mov;
      _paso = 0;
      _desde = _ang - 90;
      _tPaso = _ms;
    }
    if (a.modo != _modoVisto) {
      _modoVisto = a.modo;
      _t0Modo = _ms;
    }
    if (!_ticker.isActive) _ticker.start();
  }

  void _cuadro(Duration _) {
    final a = Arbol.i;
    final escala = a.giroMax / 35;
    if (a.mov > 0) {
      final lista = pasos[a.mov];
      final p = lista[_paso];
      final double t = (_ms - _tPaso) * a.velMov / 100;
      final meta = p[0] * escala;
      if (t < p[1]) {
        _ang = 90 + _desde + (meta - _desde) * (1 - math.cos(t / p[1] * math.pi)) / 2;
      } else {
        _ang = 90 + meta;
        if (t >= p[1] + p[2]) {
          _paso = (_paso + 1) % lista.length;
          _desde = meta;
          _tPaso = _ms;
        }
      }
    } else {
      final double meta = a.angulo.clamp(90 - a.giroMax, 90 + a.giroMax).toDouble();
      final v = 0.8 * a.velMov / 100 * 4; // ~4 pasos de 15 ms por cuadro
      _ang = (meta - _ang).abs() <= v ? meta : _ang + (meta > _ang ? v : -v);
    }
    final sigue = a.mov > 0 || (a.lucesOn && a.modo > 0) || (_ang - a.angulo).abs() > 0.01;
    setState(() {});
    if (!sigue) _ticker.stop();
  }

  List<int> _coloresAhora() {
    final a = Arbol.i;
    if (!a.lucesOn) return List.filled(81, 0);
    if (a.modo == 1) return ((_ms - _t0Modo) ~/ 500).isOdd ? List.filled(81, 0) : a.focosColor;
    if (a.modo == 2) {
      final total = secuenciaMs.reduce((x, y) => x + y);
      int t = (_ms - _t0Modo) % total, k = 0;
      while (t >= secuenciaMs[k]) {
        t -= secuenciaMs[k];
        k++;
      }
      return _seq[k];
    }
    return a.focosColor;
  }

  double get _giro => (_ang - 90) * math.pi / 180 + _vista;

  void _tocarArbol(Offset p, Size size, {required bool inicio}) {
    final k = GeometriaArbol(size, _giro).tocado(p);
    if (inicio) {
      if (k >= 0) {
        _ultimoPintado = k;
        _arrastreX = null;
        Arbol.i.pintar(k);
      } else {
        _ultimoPintado = null;
        _arrastreX = p.dx;
        _vistaInicio = _vista;
      }
      return;
    }
    if (_arrastreX != null) {
      setState(() => _vista = _vistaInicio + (p.dx - _arrastreX!) * 0.012);
    } else if (Arbol.i.herramienta == 0 && k >= 0 && k != _ultimoPintado) {
      _ultimoPintado = k;
      Arbol.i.pintar(k, soloUno: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = Arbol.i;
    final colorChip = a.lucesOn ? Color(0xFF000000 | a.color) : const Color(0xFF333333);
    return Stack(children: [
      Positioned(left: 22, top: 6, width: 346, child: Image.asset(img('serie_luces_navidenas.png'))),
      // Etiqueta de Bluetooth (tócala para conectar)
      Positioned(
        left: 124,
        top: 27,
        width: 142,
        height: 33,
        child: GestureDetector(
          onTap: a.conectado ? null : a.conectar,
          child: AnimatedOpacity(
            opacity: a.estado == Estado.buscando || a.estado == Estado.conectando ? 0.5 : 1,
            duration: const Duration(milliseconds: 300),
            child: Image.asset(img(a.conectado ? 'esp32_conectado.png' : 'esp32_desconectado.png'), fit: BoxFit.contain),
          ),
        ),
      ),
      // Ventana con el árbol
      Positioned(
        left: 34,
        top: 81,
        width: 322,
        height: 292,
        child: Container(
          decoration: BoxDecoration(
            gradient: const RadialGradient(center: Alignment(0, -0.2), radius: 0.9, colors: [Color(0xFF22407A), cMarino]),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cOro, width: 3),
            boxShadow: const [
              BoxShadow(color: Color(0xFF6E120F), spreadRadius: 3),
              BoxShadow(color: Color(0x73000000), offset: Offset(0, 6)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: LayoutBuilder(builder: (context, box) {
              final size = Size(box.maxWidth, box.maxHeight);
              return Stack(children: [
                Positioned.fill(
                  child: GestureDetector(
                    onPanDown: (d) => _tocarArbol(d.localPosition, size, inicio: true),
                    onPanUpdate: (d) => _tocarArbol(d.localPosition, size, inicio: false),
                    child: CustomPaint(painter: PintorArbol(_coloresAhora(), _giro)),
                  ),
                ),
                Positioned(
                  left: 6,
                  top: 8,
                  width: 58,
                  child: Column(children: [
                    for (int k = 0; k < 4; k++) ...[
                      if (k > 0) const SizedBox(height: 5),
                      BotonPixel(
                        texto: herramientas[k],
                        alto: 28,
                        letra: 6,
                        elegido: a.herramienta == k,
                        alTocar: () => a.ponerHerramienta(k),
                      ),
                    ],
                  ]),
                ),
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xD914213D),
                      border: Border.all(color: cOro, width: 2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: colorChip, border: Border.all(color: cCafeBorde, width: 2))),
                      const SizedBox(width: 5),
                      Text(a.lucesOn ? modos[a.modo] : 'APAGADO', style: ps(6, cCrema)),
                    ]),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 4,
                  child: IgnorePointer(
                    child: Text('Toca un foco · arrastra para girar',
                        textAlign: TextAlign.center, style: vt(15, const Color(0xFFAAB7D8))),
                  ),
                ),
              ]);
            }),
          ),
        ),
      ),
      // Panel de luces y movimiento
      Positioned(
        left: 26,
        top: 380,
        width: 338,
        height: 378,
        child: Container(
          padding: const EdgeInsets.fromLTRB(30, 52, 30, 40),
          decoration: BoxDecoration(image: DecorationImage(image: AssetImage(img('panel_centro.png')), fit: BoxFit.fill)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('LUCES', style: ps(12, cRojoTit))),
              Interruptor(valor: a.lucesOn, cambio: a.ponerLucesOn),
            ]),
            const SizedBox(height: 7),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (int k = 0; k < colores.length; k++)
                GestureDetector(
                  onTap: () => a.ponerColor(colores[k][1] as int, k),
                  child: SizedBox(
                    width: 32,
                    height: 32,
                    child: Center(
                      child: Transform.translate(
                        offset: Offset(0, a.idxColor == k ? -2 : 0),
                        child: Transform.scale(
                          scale: a.idxColor == k ? 1.15 : 1,
                          child: Image.asset(img('cuadrado_color_${colores[k][0]}.png'), width: 26, filterQuality: FilterQuality.none),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 7),
            Barra(
              min: 0,
              max: 359,
              valor: a.hue.toDouble(),
              cambio: (v) => a.ponerHue(v.round()),
              arcoiris: const LinearGradient(colors: [
                Color(0xFFFF0000),
                Color(0xFFFFFF00),
                Color(0xFF00FF00),
                Color(0xFF00FFFF),
                Color(0xFF0000FF),
                Color(0xFFFF00FF),
                Color(0xFFFF0000),
              ]),
            ),
            const SizedBox(height: 7),
            Row(children: [
              for (int k = 0; k < 3; k++) ...[
                if (k > 0) const SizedBox(width: 6),
                Expanded(child: BotonPixel(texto: modos[k], alto: 31, letra: 7, elegido: a.lucesOn && a.modo == k, alTocar: () => a.ponerModo(k))),
              ],
            ]),
            const SizedBox(height: 8),
            Container(height: 3, decoration: BoxDecoration(color: const Color(0xFFE2C79A), borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text('MOVIMIENTO', style: ps(11, const Color(0xFF8A5A0B)))),
              Text(a.mov > 0 ? movs[a.mov - 1] : (a.angulo == 90 ? '90° centro' : '${a.angulo}°'), style: vt(20)),
            ]),
            const SizedBox(height: 7),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _boton('direccion_izquierda.png', 48, () => a.girar(-10)),
              const SizedBox(width: 20),
              _boton('direccion_centro.png', 42, a.centrar),
              const SizedBox(width: 20),
              _boton('direccion_derecha.png', 48, () => a.girar(10)),
            ]),
            const SizedBox(height: 7),
            Row(children: [
              for (int k = 0; k < 3; k++) ...[
                if (k > 0) const SizedBox(width: 6),
                Expanded(child: BotonPixel(texto: movs[k], alto: 31, letra: 7, elegido: a.mov == k + 1, alTocar: () => a.ponerMov(k + 1))),
              ],
            ]),
          ]),
        ),
      ),
    ]);
  }

  Widget _boton(String imagen, double ancho, VoidCallback alTocar) => GestureDetector(
        onTap: alTocar,
        child: Image.asset(img(imagen), width: ancho, filterQuality: FilterQuality.none),
      );
}

// =====================================================================
//  AJUSTES
// =====================================================================
class PantallaAjustes extends StatefulWidget {
  const PantallaAjustes({super.key});
  @override
  State<PantallaAjustes> createState() => _PantallaAjustesState();
}

class _PantallaAjustesState extends State<PantallaAjustes> {
  Future<void> _actualizar() async {
    final a = Arbol.i;
    if (!a.conectado) {
      _aviso('Primero conecta el árbol.');
      return;
    }
    final res = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
    final bytes = res?.files.single.bytes;
    if (bytes == null || !mounted) return;
    final avance = ValueNotifier<double>(0);
    final texto = ValueNotifier<String>('Preparando…');
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: cCrema,
        title: Text('ACTUALIZANDO', style: ps(11, cRojoTit)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          ValueListenableBuilder<double>(
            valueListenable: avance,
            builder: (_, v, __) => LinearProgressIndicator(value: v, color: cRojo, backgroundColor: Colors.white),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<String>(valueListenable: texto, builder: (_, t, __) => Text(t, style: vt(20))),
          const SizedBox(height: 6),
          Text('No cierres la app ni apagues el árbol.', style: vt(16)),
        ]),
      ),
    );
    String fin;
    try {
      await a.actualizar(bytes, (x, t) {
        avance.value = x;
        texto.value = t;
      });
      fin = '¡Listo! El árbol se reinicia y se vuelve a conectar solo.';
    } catch (e) {
      fin = 'No se pudo actualizar: $e';
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    _aviso(fin);
  }

  void _aviso(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Widget _titulo(String icono, double ancho, String texto, Color color) => Row(children: [
        Image.asset(img(icono), width: ancho, filterQuality: FilterQuality.none),
        const SizedBox(width: 10),
        Expanded(child: Text(texto, style: ps(11, color))),
      ]);

  Widget _fila(String nombre, Widget barra, String valor) => Row(children: [
        SizedBox(width: 78, child: Text(nombre, style: ps(7).copyWith(height: 1.4))),
        const SizedBox(width: 10),
        Expanded(child: barra),
        const SizedBox(width: 10),
        SizedBox(width: 44, child: Text(valor, textAlign: TextAlign.right, style: vt(19))),
      ]);

  @override
  Widget build(BuildContext context) {
    final a = Arbol.i;
    return Stack(children: [
      EstadoChico(alMantener: _actualizar),
      Positioned(
        left: 20,
        top: 133,
        width: 350,
        child: Column(children: [
          // MOVIMIENTO
          Marco(
            archivo: 'panel_astas_dorado.png',
            padding: const EdgeInsets.fromLTRB(28, 28, 28, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _titulo('menu_control.png', 28, 'MOVIMIENTO', const Color(0xFF8A5A0B)),
              const SizedBox(height: 10),
              _fila(
                'VELOCIDAD',
                Barra(min: 50, max: 300, valor: a.velMov.toDouble(), cambio: (v) => a.ponerVelMov(v.round()), perilla: cOro, relleno: cOro),
                '${(a.velMov / 100).toStringAsFixed(1)}×',
              ),
              const SizedBox(height: 10),
              _fila(
                'GIRO MÁXIMO',
                Barra(min: 10, max: 35, valor: a.giroMax.toDouble(), cambio: (v) => a.ponerGiroMax(v.round()), perilla: cOro, relleno: cOro),
                '±${a.giroMax}°',
              ),
              const SizedBox(height: 10),
              _fila(
                'CORREGIR CENTRO',
                Barra(min: -15, max: 15, valor: a.corrCentro.toDouble(), cambio: (v) => a.ponerCorrCentro(v.round()), perilla: cOro),
                '${a.corrCentro}°',
              ),
            ]),
          ),
          const SizedBox(height: 8),
          // LUCES
          Marco(
            archivo: 'panel_nariz_rojo.png',
            padding: const EdgeInsets.fromLTRB(28, 28, 28, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _titulo('menu_luces.png', 24, 'LUCES', cRojoTit),
              const SizedBox(height: 10),
              Row(children: [
                Text('BRILLO', style: ps(8)),
                const SizedBox(width: 10),
                Expanded(
                  child: Barra(min: 10, max: 100, valor: a.brillo.toDouble(), cambio: (v) => a.ponerBrillo(v.round()), perilla: cRojo, relleno: cRojo),
                ),
                const SizedBox(width: 10),
                SizedBox(width: 40, child: Text('${a.brillo}%', textAlign: TextAlign.right, style: vt(20))),
              ]),
            ]),
          ),
          const SizedBox(height: 8),
          // CONEXIÓN
          Marco(
            archivo: 'panel_modo_fiesta.png',
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 18),
            child: Row(children: [
              const Icon(Icons.bluetooth, color: Color(0xFF1F5FBF), size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: BotonPixel(
                  texto: 'BUSCAR ÁRBOL',
                  alto: 38,
                  letra: 7,
                  fondo: cRojo,
                  sombra: cRojoOsc,
                  color: cCrema,
                  alTocar: () async {
                    await a.olvidar();
                    await a.conectar();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: BotonPixel(texto: 'OLVIDAR', alto: 38, letra: 7, alTocar: a.olvidar)),
            ]),
          ),
          const SizedBox(height: 8),
          // PROGRAMA DEL ÁRBOL
          Marco(
            archivo: 'panel_nariz_rojo.png',
            padding: const EdgeInsets.fromLTRB(28, 26, 28, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _titulo('estrella_icono.png', 26, 'PROGRAMA DEL ÁRBOL', cRojoTit),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: Text('En el árbol:\n${a.conectado ? a.version : 'sin conexión'}', style: vt(18).copyWith(height: 1.1))),
                SizedBox(
                  width: 132,
                  child: BotonPixel(
                    texto: 'ACTUALIZAR',
                    alto: 38,
                    letra: 7,
                    fondo: const Color(0xFFF2B731),
                    sombra: const Color(0xFFB07A12),
                    color: cCafe,
                    alTocar: _actualizar,
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              Text('Por Bluetooth. No cierres la app ni apagues el árbol.', style: vt(16, cVerde)),
            ]),
          ),
        ]),
      ),
    ]);
  }
}

// =====================================================================
//  CUIDADOS
// =====================================================================
class PantallaCuidados extends StatelessWidget {
  const PantallaCuidados({super.key});

  static const puntos = [
    ['No girar el árbol con la mano.', 'Se rompen los engranes del servo.'],
    ['No usar cargador tipo C a C ni de menos de 2 A.', 'No llega la corriente y las luces fallan. Usa uno USB-A de 2 A.'],
    ['No desconectar cables con el árbol prendido.', 'Se puede dañar el primer LED de la tira.'],
    ['No dejarlo prendido toda la noche sin nadie.', 'El cargador y los LEDs se calientan.'],
    ['No mojarlo ni ponerlo junto a una ventana con lluvia.', 'Las placas hacen corto y se queman.'],
  ];

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned(left: 22, top: 6, width: 346, child: Image.asset(img('serie_luces_navidenas.png'))),
      Positioned(
        left: 0,
        right: 0,
        top: 92,
        child: Text('CUIDADOS', textAlign: TextAlign.center, style: ps(13, cCrema).copyWith(shadows: const [Shadow(color: cRojoOsc, offset: Offset(0, 3))])),
      ),
      Positioned(
        left: 29,
        top: 129,
        width: 332,
        child: Column(children: [
          for (final p in puntos) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
              decoration: BoxDecoration(
                color: cCrema,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cCafeBorde, width: 3),
                boxShadow: const [
                  BoxShadow(color: cRojo, spreadRadius: 3),
                  BoxShadow(color: Color(0x73000000), offset: Offset(0, 5)),
                ],
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: cRojo, borderRadius: BorderRadius.circular(6)),
                  child: Text('NO', style: ps(9, cCrema)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p[0], style: vt(19, cCafeBorde)),
                    const SizedBox(height: 2),
                    Text('→ ${p[1]}', style: vt(16, cVerde)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 15),
          ],
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: cRojo,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: cOro, width: 3),
              boxShadow: const [
                BoxShadow(color: Color(0xFF6E120F), spreadRadius: 3),
                BoxShadow(color: Color(0x73000000), offset: Offset(0, 5)),
              ],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('SI ALGO SALE MAL', style: ps(9, cOro)),
              const SizedBox(height: 6),
              Text(
                'Apaga el switch, desconecta el cargador y avisa a un adulto. Si algo huele a quemado o sale humo, aléjate y no le eches agua.',
                style: vt(18, cCrema).copyWith(height: 1.1),
              ),
            ]),
          ),
        ]),
      ),
    ]);
  }
}
