import 'dart:math';

import 'package:flutter/material.dart';

import '../config.dart';
import '../modelos.dart';
import '../reportes/datos_reporte.dart';

/// Serie de una variable con su banda permitida, los tramos con la puerta abierta y detalle al señalar.
class Grafica extends StatefulWidget {
  final List<Lectura> serie; // orden cronológico
  final bool temperatura;
  final List<EventoPuerta> puertas;
  const Grafica({super.key, required this.serie, required this.temperatura, this.puertas = const []});
  @override
  State<Grafica> createState() => _GraficaState();
}

class _GraficaState extends State<Grafica> {
  int? _sel;

  @override
  Widget build(BuildContext context) {
    final t = widget.temperatura;
    double valor(Lectura l) => t ? l.temperatura : l.humedad;
    if (widget.serie.isEmpty) return const SizedBox(height: 220, child: Center(child: Text('Sin mediciones en este filtro')));
    final s = reducir(widget.serie, valor, 700);
    if (_sel != null && _sel! >= s.length) _sel = null;
    final l = _sel == null ? null : s[_sel!];
    final unidad = t ? '°C' : '%';
    final ultima = s.last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 22,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: l == null
                ? Text(
                    'Permitido: ${(t ? ultima.tMin : ultima.hMin).toStringAsFixed(1)} a ${(t ? ultima.tMax : ultima.hMax).toStringAsFixed(1)} $unidad',
                  )
                : Text(
                    '${fechaHora(l.fecha)}   ${valor(l).toStringAsFixed(1)} $unidad   ${_condicion(l)}${_abierta(l) ? '   Puerta abierta' : ''}',
                    style: (t ? l.tempFuera : l.humFuera) ? Tono.alerta : TextStyle(fontWeight: FontWeight.w700, color: Tono.marca),
                  ),
          ),
        ),
        SizedBox(
          height: 210,
          child: LayoutBuilder(
            builder: (_, c) {
              void elegir(Offset p) {
                final i = ((p.dx - _Pintor.izq) / (c.maxWidth - _Pintor.izq - _Pintor.der) * (s.length - 1)).round();
                setState(() => _sel = i.clamp(0, s.length - 1));
              }

              return MouseRegion(
                onHover: (e) => elegir(e.localPosition),
                onExit: (_) => setState(() => _sel = null),
                child: GestureDetector(
                  onTapDown: (d) => elegir(d.localPosition),
                  onHorizontalDragUpdate: (d) => elegir(d.localPosition),
                  child: Semantics(
                    label:
                        'Gráfica de ${t ? 'temperatura' : 'humedad'}, ${widget.serie.length} mediciones, última ${valor(ultima).toStringAsFixed(1)} $unidad',
                    child: CustomPaint(size: Size(c.maxWidth, 210), painter: _Pintor(s, t, _sel, [for (final x in s) _abierta(x)])),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  bool _abierta(Lectura l) =>
      widget.puertas.any((p) => p.camara == l.camara && !l.fecha.isBefore(p.abiertaEn) && (p.cerradaEn == null || l.fecha.isBefore(p.cerradaEn!)));

  String _condicion(Lectura l) {
    final (v, lo, hi) = widget.temperatura ? (l.temperatura, l.tMin, l.tMax) : (l.humedad, l.hMin, l.hMax);
    return v > hi
        ? 'Por arriba'
        : v < lo
        ? 'Por debajo'
        : 'Normal';
  }
}

class _Pintor extends CustomPainter {
  static const izq = 38.0, der = 10.0, sup = 8.0, inf = 26.0;
  final List<Lectura> s;
  final bool temperatura;
  final int? sel;
  final List<bool> abierta;
  final bool oscuro = Tono.oscuro;
  _Pintor(this.s, this.temperatura, this.sel, this.abierta);

  double _v(Lectura l) => temperatura ? l.temperatura : l.humedad;
  double _lo(Lectura l) => temperatura ? l.tMin : l.hMin;
  double _hi(Lectura l) => temperatura ? l.tMax : l.hMax;

  @override
  void paint(Canvas canvas, Size size) {
    var a = s.map((l) => min(_v(l), _lo(l))).reduce(min), b = s.map((l) => max(_v(l), _hi(l))).reduce(max);
    final m = max((b - a) * 0.12, 0.8);
    a -= m;
    b += m;
    final w = size.width - izq - der, h = size.height - sup - inf;
    double x(int i) => izq + (s.length == 1 ? w / 2 : w * i / (s.length - 1));
    double y(double v) => sup + h * (b - v) / (b - a);

    // Banda permitida vigente en cada medición.
    final banda = Path()..moveTo(x(0), y(_hi(s.first)));
    for (var i = 1; i < s.length; i++) {
      banda.lineTo(x(i), y(_hi(s[i])));
    }
    for (var i = s.length - 1; i >= 0; i--) {
      banda.lineTo(x(i), y(_lo(s[i])));
    }
    canvas.drawPath(banda..close(), Paint()..color = oscuro ? Paleta.gris.withValues(alpha: 0.45) : Paleta.claro);

    void texto(String t, Offset o, {TextAlign lado = TextAlign.left}) {
      final p = TextPainter(
        text: TextSpan(
          text: t,
          style: TextStyle(color: Tono.texto, fontSize: 11, fontFamily: 'Roboto'),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      p.paint(
        canvas,
        o -
            Offset(
              lado == TextAlign.right
                  ? p.width
                  : lado == TextAlign.center
                  ? p.width / 2
                  : 0,
              p.height / 2,
            ),
      );
    }

    for (var k = 0; k <= 4; k++) {
      final v = a + (b - a) * k / 4;
      texto(v.toStringAsFixed(b - a < 8 ? 1 : 0), Offset(izq - 6, y(v)), lado: TextAlign.right);
    }
    canvas.drawLine(Offset(izq, sup + h), Offset(izq + w, sup + h), Paint()..color = Tono.texto);

    // Límites punteados.
    final limite = Paint()
      ..color = Paleta.rojo
      ..strokeWidth = oscuro ? 2 : 1.2;
    for (final f in [_lo, _hi]) {
      for (var px = 0.0; px < w; px += 9) {
        final i = s.length == 1 ? 0 : (px / w * (s.length - 1)).round();
        canvas.drawLine(Offset(izq + px, y(f(s[i]))), Offset(izq + min(px + 5, w), y(f(s[i]))), limite);
      }
    }

    // Tramos con la puerta abierta, sobre el eje.
    final puerta = Paint()
      ..color = Tono.texto
      ..strokeWidth = 5;
    for (var i = 0; i < s.length; i++) {
      if (abierta[i]) canvas.drawLine(Offset(x(i) - 1.5, sup + h - 3), Offset(x(min(i + 1, s.length - 1)) + 1.5, sup + h - 3), puerta);
    }

    final linea = Path()..moveTo(x(0), y(_v(s.first)));
    for (var i = 1; i < s.length; i++) {
      linea.lineTo(x(i), y(_v(s[i])));
    }
    canvas.drawPath(
      linea,
      Paint()
        ..color = Tono.marca
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    final rojo = Paint()..color = Paleta.rojo;
    for (var i = 0; i < s.length; i++) {
      if (_v(s[i]) < _lo(s[i]) || _v(s[i]) > _hi(s[i])) canvas.drawCircle(Offset(x(i), y(_v(s[i]))), s.length > 150 ? 1.6 : 3, rojo);
    }

    final marcas = s.length == 1 ? 1 : min(size.width < 420 ? 3 : 5, s.length);
    for (var k = 0; k < marcas; k++) {
      final i = marcas == 1 ? 0 : (k * (s.length - 1) / (marcas - 1)).round();
      texto(
        fechaCorta(s[i].fecha),
        Offset(x(i), size.height - 10),
        lado: marcas == 1
            ? TextAlign.center
            : k == 0
            ? TextAlign.left
            : k == marcas - 1
            ? TextAlign.right
            : TextAlign.center,
      );
    }

    if (sel != null) {
      final o = Offset(x(sel!), y(_v(s[sel!])));
      canvas.drawLine(Offset(o.dx, sup), Offset(o.dx, sup + h), Paint()..color = Tono.texto);
      canvas.drawCircle(o, 6, Paint()..color = Tono.tarjeta);
      canvas.drawCircle(o, 4.5, Paint()..color = Tono.marca);
    }
  }

  @override
  bool shouldRepaint(_Pintor o) => o.sel != sel || o.oscuro != oscuro || !identical(o.s, s);
}
