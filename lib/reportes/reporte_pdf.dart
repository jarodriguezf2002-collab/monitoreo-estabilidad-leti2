import 'dart:math';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../modelos.dart';
import 'datos_reporte.dart';

final _azul = PdfColor.fromHex('#003DA5');
final _rojo = PdfColor.fromHex('#C8102E');
final _gris = PdfColor.fromHex('#666666');
final _claro = PdfColor.fromHex('#EDEDED');

/// El detalle del PDF se limita para que siga siendo legible; el Excel lleva todas las filas.
const int kMaxFilasPdf = 1000;

pw.TextStyle _t(double tam, {PdfColor? color, bool negrita = false}) => pw.TextStyle(
    fontSize: tam, color: color ?? _gris, fontWeight: negrita ? pw.FontWeight.bold : pw.FontWeight.normal);

/// La letra incluida cubre los alfabetos latinos; otros símbolos (por ejemplo, emojis) se sustituyen.
String _s(String v) => String.fromCharCodes(
    v.replaceAll('→', '->').runes.map((r) => r < 0x180 || (r >= 0x2013 && r <= 0x2026) ? r : 63));

Future<Uint8List> generarPdf(DatosReporte d) {
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: pw.Font.ttf(d.letra), bold: pw.Font.ttf(d.letraNegrita)),
    title: 'Reporte de estabilidad ${d.codigo}', author: _s(d.usuario), creator: 'Monitoreo de Estabilidad - Grupo Leti');
  final logo = pw.MemoryImage(d.logo);

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    maxPages: 400,
    margin: const pw.EdgeInsets.fromLTRB(34, 26, 34, 26),
    header: (_) => pw.Column(children: [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
        pw.Image(logo, width: 108),
        pw.SizedBox(width: 16),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Reporte de estabilidad', style: _t(16, color: _azul, negrita: true)),
            pw.Text('Temperatura y humedad relativa en cámaras de estabilidad', style: _t(9)),
          ]),
        ),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text(d.codigo, style: _t(9, color: _azul, negrita: true)),
          pw.Text(fechaHora(d.emitido), style: _t(8)),
        ]),
      ]),
      pw.Container(height: 1.5, color: _azul, margin: const pw.EdgeInsets.only(top: 8, bottom: 12)),
    ]),
    footer: (c) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 8),
      padding: const pw.EdgeInsets.only(top: 5),
      decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _claro))),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Laboratorios Leti, S.A.V.${d.simulacion ? '   |   SIMULACIÓN' : ''}', style: _t(7.5)),
        pw.Text('Página ${c.pageNumber} de ${c.pagesCount}', style: _t(7.5)),
      ]),
    ),
    build: (_) => [
      _ficha(d),
      if (d.simulacion) ...[
        pw.SizedBox(height: 8),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(7),
          color: _rojo,
          child: pw.Text('Datos generados por la simulación 3D. No son mediciones de planta.', style: _t(9, color: PdfColors.white, negrita: true)),
        ),
      ],
      _titulo('Resumen por cámara'),
      _tablaResumen(d),
      for (final c in d.camaras) ..._graficas(d, c),
      ..._alarmas(d),
      _firmas(),
      ..._detalle(d),
    ],
  ));
  return doc.save();
}

pw.Widget _titulo(String t) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 16, bottom: 7), child: pw.Text(t, style: _t(12, color: _azul, negrita: true)));

pw.Widget _ficha(DatosReporte d) {
  pw.Widget dato(String k, String v) => pw.Expanded(
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(k, style: _t(7.5)),
          pw.SizedBox(height: 1),
          pw.Text(_s(v), style: _t(9, color: _azul, negrita: true)),
        ]),
      );
  return pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(color: _claro, borderRadius: pw.BorderRadius.circular(4)),
    child: pw.Column(children: [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [dato('Emitido por', d.usuario), dato('Origen de los datos', d.origen)]),
      pw.SizedBox(height: 7),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        dato('Período', d.periodo),
        dato('Contenido', '${d.vista}, ${d.lecturas.length} mediciones'),
      ]),
    ]),
  );
}

pw.Widget _tabla(List<String> cab, List<List<String>> filas, Map<int, pw.TableColumnWidth> anchos,
        {bool Function(int fila)? alerta, Set<int> derecha = const {}, double tam = 8}) =>
    pw.Table(
      columnWidths: anchos,
      border: pw.TableBorder(horizontalInside: pw.BorderSide(color: _claro, width: 0.7), bottom: pw.BorderSide(color: _azul, width: 0.8)),
      children: [
        pw.TableRow(
          repeat: true,
          decoration: pw.BoxDecoration(color: _azul),
          children: [
            for (var c = 0; c < cab.length; c++)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                child: pw.Text(cab[c], textAlign: derecha.contains(c) ? pw.TextAlign.right : null, style: _t(tam, color: PdfColors.white, negrita: true)),
              ),
          ],
        ),
        for (var f = 0; f < filas.length; f++)
          pw.TableRow(children: [
            for (var c = 0; c < filas[f].length; c++)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3.5),
                child: pw.Text(
                  _s(filas[f][c]),
                  textAlign: derecha.contains(c) ? pw.TextAlign.right : null,
                  style: _t(tam, color: alerta?.call(f) ?? false ? _rojo : null, negrita: c == filas[f].length - 1 && (alerta?.call(f) ?? false)),
                ),
              ),
          ]),
      ],
    );

pw.Widget _tablaResumen(DatosReporte d) => _tabla(
      ['Cámara', 'Variable', 'Parámetro', 'Mínimo', 'Promedio', 'Máximo', 'En rango'],
      [
        for (final c in d.camaras) ...() {
          final r = Resumen.de(d.serie(c));
          final p = d.parametros[c]!;
          String f(double? v, String u) => v == null ? '-' : '${v.toStringAsFixed(1)} $u';
          final en = r == null ? 'Sin datos' : '${r.cumplimiento.toStringAsFixed(1)} % de ${r.total}';
          return [
            [c, 'Temperatura', '${p.tMin.toStringAsFixed(1)} a ${p.tMax.toStringAsFixed(1)} °C', f(r?.tMin, '°C'), f(r?.tProm, '°C'), f(r?.tMax, '°C'), en],
            ['', 'Humedad', '${p.hMin.toStringAsFixed(1)} a ${p.hMax.toStringAsFixed(1)} %', f(r?.hMin, '%'), f(r?.hProm, '%'), f(r?.hMax, '%'), ''],
          ];
        }(),
      ],
      const {
        0: pw.FlexColumnWidth(1.7), 1: pw.FlexColumnWidth(1.3), 2: pw.FlexColumnWidth(1.6), 3: pw.FlexColumnWidth(1.1),
        4: pw.FlexColumnWidth(1.1), 5: pw.FlexColumnWidth(1.1), 6: pw.FlexColumnWidth(1.4),
      },
      derecha: const {3, 4, 5, 6},
    );

List<pw.Widget> _graficas(DatosReporte d, String camara) {
  final s = d.serie(camara);
  return [
    // Inseparable evita que una gráfica quede partida entre dos páginas (RF-40).
    pw.Inseparable(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      _titulo('Tendencia: $camara'),
      _grafica('Temperatura (°C)', s, (l) => l.temperatura, (l) => l.tMin, (l) => l.tMax),
    ])),
    pw.SizedBox(height: 10),
    pw.Inseparable(child: _grafica('Humedad relativa (%)', s, (l) => l.humedad, (l) => l.hMin, (l) => l.hMax)),
  ];
}

pw.Widget _grafica(String titulo, List<Lectura> completa, double Function(Lectura) val, double Function(Lectura) inf, double Function(Lectura) sup) {
  const ancho = 527.0, alto = 138.0, izq = 34.0, der = 8.0, arr = 6.0, aba = 18.0;
  const w = ancho - izq - der, h = alto - arr - aba;
  final s = reducir(completa, val, 400);
  if (s.isEmpty) return pw.Text('$titulo: sin mediciones en el período.', style: _t(9));
  var lo = s.map((l) => min(val(l), inf(l))).reduce(min), hi = s.map((l) => max(val(l), sup(l))).reduce(max);
  final m = (hi - lo) * 0.08;
  lo -= m;
  hi += m;
  double px(int i) => izq + (s.length == 1 ? w / 2 : i / (s.length - 1) * w);
  double py(double v) => aba + (v - lo) / (hi - lo) * h;
  final marcas = min(6, s.length);
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    pw.Row(children: [
      pw.Text(titulo, style: _t(9, color: _azul, negrita: true)),
      pw.Spacer(),
      pw.Container(width: 12, height: 7, color: _claro),
      pw.Text('  Rango permitido     ', style: _t(7.5)),
      pw.Container(width: 6, height: 6, decoration: pw.BoxDecoration(color: _rojo, shape: pw.BoxShape.circle)),
      pw.Text('  Fuera de rango', style: _t(7.5)),
    ]),
    pw.SizedBox(height: 4),
    pw.SizedBox(
      width: ancho,
      height: alto,
      child: pw.Stack(children: [
        pw.CustomPaint(
          size: const PdfPoint(ancho, alto),
          painter: (g, _) {
            // Banda del rango permitido, según los límites vigentes en cada lectura.
            g.setFillColor(_claro);
            if (s.length == 1) {
              g.drawRect(izq, py(inf(s[0])), w, py(sup(s[0])) - py(inf(s[0])));
            } else {
              g.moveTo(px(0), py(inf(s[0])));
              for (var i = 1; i < s.length; i++) {
                g.lineTo(px(i), py(inf(s[i])));
              }
              for (var i = s.length - 1; i >= 0; i--) {
                g.lineTo(px(i), py(sup(s[i])));
              }
              g.closePath();
            }
            g.fillPath();
            g
              ..setStrokeColor(_gris)
              ..setLineWidth(0.6)
              ..moveTo(izq, alto - arr)
              ..lineTo(izq, aba)
              ..lineTo(ancho - der, aba)
              ..strokePath();
            g
              ..setStrokeColor(_azul)
              ..setLineWidth(1.2)
              ..moveTo(px(0), py(val(s[0])));
            for (var i = 1; i < s.length; i++) {
              g.lineTo(px(i), py(val(s[i])));
            }
            g.strokePath();
            for (var i = 0; i < s.length; i++) {
              final v = val(s[i]);
              final fuera = v < inf(s[i]) || v > sup(s[i]);
              if (!fuera && s.length > 80) continue;
              g
                ..setFillColor(fuera ? _rojo : _azul)
                ..drawEllipse(px(i), py(v), fuera ? 1.9 : 1.3, fuera ? 1.9 : 1.3)
                ..fillPath();
            }
          },
        ),
        for (var k = 0; k <= 4; k++)
          pw.Positioned(
            left: 0,
            top: alto - py(lo + (hi - lo) * k / 4) - 4,
            child: pw.SizedBox(width: izq - 5, child: pw.Text((lo + (hi - lo) * k / 4).toStringAsFixed(1), textAlign: pw.TextAlign.right, style: _t(7))),
          ),
        for (var k = 0; k < marcas; k++)
          () {
            final i = marcas == 1 ? 0 : (k * (s.length - 1) / (marcas - 1)).round();
            return pw.Positioned(
              left: (px(i) - 27).clamp(0.0, ancho - 54).toDouble(),
              top: alto - aba + 5,
              child: pw.SizedBox(width: 54, child: pw.Text(fechaCorta(s[i].fecha), textAlign: pw.TextAlign.center, style: _t(7))),
            );
          }(),
      ]),
    ),
  ]);
}

List<pw.Widget> _alarmas(DatosReporte d) => [
      _titulo('Alarmas del período (${d.alarmas.length})'),
      if (d.alarmas.isEmpty)
        pw.Text('No se registraron alarmas en el período.', style: _t(9))
      else
        _tabla(
          ['Inicio', 'Cámara', 'Condición', 'Extremo', 'Causa probable', 'Resolución y observación'],
          [
            for (final a in d.alarmas)
              [
                fechaHora(a.abiertaEn),
                a.camara.replaceFirst('Cámara ', ''),
                '${a.nombreVariable} ${a.sentido.toLowerCase()} de ${a.limite.toStringAsFixed(1)} ${a.unidad}',
                '${a.valorExtremo.toStringAsFixed(1)} ${a.unidad}',
                a.causa,
                a.resueltaEn == null ? a.estado : '${a.observacion}\n${a.resueltaPor}, ${fechaHora(a.resueltaEn!)}',
              ],
          ],
          const {
            0: pw.FlexColumnWidth(1.25), 1: pw.FlexColumnWidth(1.1), 2: pw.FlexColumnWidth(1.6), 3: pw.FlexColumnWidth(0.95),
            4: pw.FlexColumnWidth(2.3), 5: pw.FlexColumnWidth(2.3),
          },
          tam: 7.5,
        ),
    ];

List<pw.Widget> _detalle(DatosReporte d) {
  final filas = d.lecturas.take(kMaxFilasPdf).toList();
  return [
    _titulo('Detalle de mediciones'),
    if (d.lecturas.length > kMaxFilasPdf)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 6),
        child: pw.Text('Se listan las $kMaxFilasPdf más recientes de ${d.lecturas.length}. El detalle completo está en el reporte de Excel.', style: _t(8.5)),
      ),
    if (filas.isEmpty)
      pw.Text('Sin mediciones para el filtro aplicado.', style: _t(9))
    else
      _tabla(
        ['Fecha y hora', 'Cámara', 'Temperatura', 'Humedad', 'Condición'],
        [
          for (final l in filas)
            [fechaHora(l.fecha), l.camara, '${l.temperatura.toStringAsFixed(1)} °C', '${l.humedad.toStringAsFixed(1)} %', l.condicion],
        ],
        const {
          0: pw.FlexColumnWidth(1.8), 1: pw.FlexColumnWidth(1.7), 2: pw.FlexColumnWidth(1.1), 3: pw.FlexColumnWidth(1), 4: pw.FlexColumnWidth(2.6),
        },
        alerta: (f) => filas[f].esAlerta,
        derecha: const {2, 3},
      ),
  ];
}

pw.Widget _firmas() => pw.Inseparable(
      child: pw.Padding(
        padding: const pw.EdgeInsets.only(top: 46),
        child: pw.Row(children: [
          for (final (i, r) in ['Elaborado por', 'Revisado por', 'Aprobado por'].indexed) ...[
            if (i > 0) pw.SizedBox(width: 26),
            pw.Expanded(
              child: pw.Container(
                padding: const pw.EdgeInsets.only(top: 5),
                decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _gris, width: 0.7))),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text(r, style: _t(8.5, color: _azul, negrita: true)),
                  pw.Text('Nombre, firma y fecha', style: _t(7.5)),
                ]),
              ),
            ),
          ],
        ]),
      ),
    );
