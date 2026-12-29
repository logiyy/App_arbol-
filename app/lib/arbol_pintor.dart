// Dibujo del árbol con sus 80 focos y la estrella (el mismo de la app web y del diseño).
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'datos.dart';

const double _sinE = 0.22;
final double _cosE = math.sqrt(1 - _sinE * _sinE);
const List<double> _pisos = [18, 42, 64, 86, 106, 124, 141];
const double _punta = 163;

double _r(double z) => math.max(0, 66 - (z - 20) * 0.42);
int _pisoDe(double z) {
  int t = 0;
  for (int i = 0; i < _pisos.length; i++) {
    if (z >= _pisos[i]) t = i;
  }
  return t;
}

Color _c(int rgb) => Color(0xFF000000 | rgb);
int _mezcla(int a, int b, double k) {
  int canal(int s) {
    final x = (a >> s) & 255, y = (b >> s) & 255;
    return (x + (y - x) * k).round() & 255;
  }

  return (canal(16) << 16) | (canal(8) << 8) | canal(0);
}

/// Dónde queda cada foco en la pantalla (para dibujar y para saber cuál se tocó).
class GeometriaArbol {
  final Size size;
  final double giro; // radianes: ángulo del servo + lo que se arrastró
  GeometriaArbol(this.size, this.giro);

  double get s => math.min(size.width / 175, size.height / 282);
  double y(double z) => size.height / 2 - (z - 70) * _cosE * s - 8;

  /// x, y en pantalla; d = profundidad (positiva = hacia el frente); r = radio; g = ángulo
  ({double x, double y, double d, double r, double g}) foco(int i) {
    final f = focos[i];
    final g = f[0] * math.pi / 180 + giro;
    final x = f[1] * math.cos(g), d = f[1] * math.sin(g);
    return (x: size.width / 2 + x * s, y: y(f[2]) + d * _sinE * s, d: d, r: f[1], g: g);
  }

  /// Índice del foco tocado (0..80) o -1.
  int tocado(Offset p) {
    int mejor = -1;
    double prof = -1e9;
    for (int i = 0; i < 80; i++) {
      final q = foco(i);
      if (q.d / q.r < -0.3) continue;
      final dx = q.x - p.dx, dy = q.y - p.dy;
      if (dx * dx + dy * dy < (9 * s) * (9 * s) && q.d > prof) {
        prof = q.d;
        mejor = i;
      }
    }
    if (mejor < 0) {
      final dx = size.width / 2 - p.dx, dy = y(181) - p.dy;
      if (dx * dx + dy * dy < (16 * s) * (16 * s)) mejor = 80;
    }
    return mejor;
  }
}

class PintorArbol extends CustomPainter {
  final List<int> colores; // 81 colores RGB (0 = apagado)
  final double giro;
  PintorArbol(this.colores, this.giro);

  @override
  void paint(Canvas canvas, Size size) {
    final geo = GeometriaArbol(size, giro);
    final s = geo.s, cx = size.width / 2;
    double y(double z) => geo.y(z);

    Shader hg(double rx, List<int> c) => ui.Gradient.linear(
          Offset(cx - rx, 0),
          Offset(cx + rx, 0),
          [for (final k in c) _c(k)],
          [for (int i = 0; i < c.length; i++) i / (c.length - 1)],
        );

    // Franja de un cilindro (la mitad de enfrente) entre dos alturas.
    void franja(double rx, double ya, double yb, Paint p) {
      final ry = rx * _sinE;
      final path = Path()
        ..moveTo(cx - rx, yb)
        ..lineTo(cx - rx, ya)
        ..arcTo(Rect.fromCenter(center: Offset(cx, ya), width: rx * 2, height: ry * 2), math.pi, -math.pi, false)
        ..lineTo(cx + rx, yb)
        ..arcTo(Rect.fromCenter(center: Offset(cx, yb), width: rx * 2, height: ry * 2), 0, math.pi, false)
        ..close();
      canvas.drawPath(path, p);
    }

    void elipse(double rx, double yc, Paint p) =>
        canvas.drawOval(Rect.fromCenter(center: Offset(cx, yc), width: rx * 2, height: rx * _sinE * 2), p);

    void foco(double x, double fy, int c, double esc, double incl) {
      final b = 4.6 * s * esc;
      final cuerpo = c == 0 ? 0xB9C4CA : c;
      canvas.save();
      canvas.translate(x, fy - b * 0.2);
      canvas.rotate(incl);
      if (c != 0) {
        canvas.drawCircle(
          Offset(0, -b * 0.4),
          b * 3,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(Offset(0, -b * 0.4), b * 3, [_c(c).withOpacity(0.5), _c(c).withOpacity(0)]),
        );
      }
      canvas.drawOval(Rect.fromCenter(center: Offset(0, b * 0.95), width: b * 2.4, height: b * 0.84),
          Paint()..color = _c(_mezcla(cuerpo, 0, 0.45)));
      canvas.drawOval(Rect.fromCenter(center: Offset(0, b * 0.78), width: b * 2.1, height: b * 0.7),
          Paint()..color = _c(_mezcla(cuerpo, 0, 0.2)));
      final flama = Path()
        ..moveTo(0, -b * 1.9)
        ..quadraticBezierTo(b * 1.2, -b * 0.9, b, b * 0.35)
        ..arcTo(Rect.fromCircle(center: Offset(0, b * 0.35), radius: b), 0, math.pi, false)
        ..quadraticBezierTo(-b * 1.2, -b * 0.9, 0, -b * 1.9)
        ..close();
      canvas.drawPath(
        flama,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            b * 1.6,
            [_c(_mezcla(cuerpo, 0xFFFFFF, c != 0 ? 0.65 : 0.5)), _c(cuerpo), _c(_mezcla(cuerpo, 0, c != 0 ? 0.3 : 0.35))],
            [0, 0.45, 1],
            TileMode.clamp,
            null,
            Offset(-b * 0.35, -b * 0.45),
            b * 0.1,
          ),
      );
      canvas.save();
      canvas.translate(-b * 0.38, -b * 0.35);
      canvas.rotate(-0.35);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: b * 0.36, height: b * 0.8),
          Paint()..color = Colors.white.withOpacity(0.6));
      canvas.restore();
      canvas.restore();
    }

    // Base y bandeja
    final rx = 70 * s;
    franja(rx, y(-38), y(-4), Paint()..shader = hg(rx, [0x8c8473, 0xe9e2d3, 0xd6cdbb, 0xa9a08e, 0x77705f]));
    elipse(rx, y(-4), Paint()..color = _c(0xe4ddcf));
    final r2 = 60 * s;
    franja(r2, y(-4), y(1), Paint()..shader = hg(r2, [0x4e9a62, 0xa7e0b3, 0x86c995, 0x5ea472, 0x3f7a50]));
    elipse(r2, y(1), Paint()..color = _c(0x9ed6aa));

    // Focos ordenados de atrás hacia adelante
    final lista = <({int i, double x, double y, double d, double f, int piso, double incl})>[];
    for (int i = 0; i < 80; i++) {
      final q = geo.foco(i);
      lista.add((i: i, x: q.x, y: q.y, d: q.d, f: q.d / q.r, piso: _pisoDe(focos[i][2]), incl: math.cos(q.g) * 0.5));
    }
    lista.sort((a, b) => a.d.compareTo(b.d));
    for (final q in lista) {
      if (q.f < 0) foco(q.x, q.y, colores[q.i], 0.85, q.incl);
    }

    // Pisos del árbol, de abajo hacia arriba, cada uno con sus focos de enfrente
    for (int t = 0; t < _pisos.length; t++) {
      final zb = _pisos[t], zt = t < 6 ? _pisos[t + 1] : _punta;
      final rs = _r(zb) + 1, rt = t < 6 ? _r(zt) - 1 : 2.5, rf = rs + 11 - t * 0.9;
      final fx = rf * s;
      franja(fx, y(zb), y(zb - 3.5), Paint()..shader = hg(fx, [0x0b4a20, 0x1f8a3c, 0x17742f, 0x0a3f1b]));
      elipse(
        fx,
        y(zb),
        Paint()
          ..shader = ui.Gradient.radial(Offset(cx, y(zb)), fx, [_c(0x3fae58), _c(0x22863b)], null, TileMode.clamp, null,
              Offset(cx - fx * 0.25, y(zb) - fx * _sinE * 0.4), 0),
      );
      final sx = rs * s, sy = rs * _sinE * s;
      final falda = Path()
        ..moveTo(cx - sx, y(zb))
        ..lineTo(cx - rt * s, y(zt))
        ..lineTo(cx + rt * s, y(zt))
        ..lineTo(cx + sx, y(zb))
        ..arcTo(Rect.fromCenter(center: Offset(cx, y(zb)), width: sx * 2, height: sy * 2), 0, math.pi, false)
        ..close();
      canvas.drawPath(falda, Paint()..shader = hg(sx, [0x0d5424, 0x2f9f4b, 0x38ad55, 0x1f8538, 0x0c4a1f]));
      for (final q in lista) {
        if (q.f >= 0 && q.piso == t) foco(q.x, q.y, colores[q.i], 0.9 + 0.2 * q.f, q.incl);
      }
    }

    // Estrella
    final c = colores[80], ex = cx, ey = y(181), r = 13 * s, sw = 2.6 * s;
    canvas.drawRect(Rect.fromLTRB(ex - sw, y(172), ex + sw, y(_punta)), Paint()..color = _c(0xc9a23a));
    if (c != 0) {
      canvas.drawCircle(
        Offset(ex, ey),
        r * 2.8,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(Offset(ex, ey), r * 2.8, [_c(c).withOpacity(0.6), _c(c).withOpacity(0)]),
      );
    }
    final cara = c != 0 ? _mezcla(c, 0xFFFFFF, 0.3) : 0xe6c14d;
    Path estrella(double dx) {
      final p = Path();
      for (int k = 0; k < 10; k++) {
        final rr = k.isOdd ? r * 0.48 : r, g = -math.pi / 2 + k * math.pi / 5;
        final pt = Offset(ex + dx + rr * math.cos(g), ey + rr * math.sin(g) + dx.abs() * 0.6);
        k == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      return p..close();
    }

    for (int d = 1; d <= 3; d++) {
      canvas.drawPath(estrella(d * s * 0.9), Paint()..color = _c(_mezcla(cara, 0, 0.35)));
    }
    canvas.drawPath(estrella(0), Paint()..color = _c(cara));
  }

  @override
  bool shouldRepaint(PintorArbol old) => true;
}
