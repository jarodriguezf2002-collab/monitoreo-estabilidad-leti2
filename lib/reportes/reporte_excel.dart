import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../modelos.dart';
import 'datos_reporte.dart';

// Se escribe el formato Open XML directamente: el paquete `excel` no admite gráficas ni imágenes.

/// Índices de estilo (posición en `cellXfs` de [_estilos]).
abstract final class _E {
  static const base = 0, titulo = 1, etiqueta = 2, valor = 3, cabecera = 4, texto = 5, decimal = 6, fecha = 7;
  static const textoAlerta = 8, decimalAlerta = 9, fechaAlerta = 10, parrafo = 11, seccion = 12, aviso = 13, porcentaje = 14;
}

class _F {
  // Marca de fecha para distinguirla de un número común.
  final DateTime v;
  const _F(this.v);
}

String _x(String s) => const HtmlEscape(HtmlEscapeMode.attribute)
    .convert(s.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), ''));

String _col(int c) => c < 26 ? String.fromCharCode(65 + c) : _col(c ~/ 26 - 1) + _col(c % 26);

/// Días desde 1899-12-30, en hora de Venezuela.
double _serial(DateTime f) => aHoraVenezuela(f).difference(DateTime.utc(1899, 12, 30)).inSeconds / 86400;

class _Hoja {
  final String nombre;
  final List<double> anchos;
  final _filas = StringBuffer();
  int fila = 0;
  int? congelar; // filas fijas
  String? filtro;
  bool dibujo = false, horizontal = false;
  List<int> saltos = const []; // filas tras las que empieza otra página impresa
  _Hoja(this.nombre, this.anchos);

  void saltar([int n = 1]) => fila += n;

  /// Agrega una fila. Cada celda es `null`, un texto, un número o un [_F].
  void agregar(List<Object?> celdas, List<int> estilos, {double? alto}) {
    fila++;
    _filas.write('<row r="$fila"${alto == null ? '' : ' ht="$alto" customHeight="1"'}>');
    for (var c = 0; c < celdas.length; c++) {
      final v = celdas[c], s = estilos[min(c, estilos.length - 1)], ref = '${_col(c)}$fila';
      _filas.write(switch (v) {
        null => '<c r="$ref" s="$s"/>',
        _F f => '<c r="$ref" s="$s"><v>${_serial(f.v)}</v></c>',
        num n => '<c r="$ref" s="$s"><v>$n</v></c>',
        _ => '<c r="$ref" s="$s" t="inlineStr"><is><t xml:space="preserve">${_x('$v')}</t></is></c>',
      });
    }
    _filas.write('</row>');
  }

  String xml(int i) => '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheetPr><tabColor rgb="FF003DA5"/><pageSetUpPr fitToPage="1"/></sheetPr>'
      '<sheetViews><sheetView showGridLines="0" ${i == 0 ? 'tabSelected="1" ' : ''}workbookViewId="0">'
      '${congelar == null ? '' : '<pane ySplit="$congelar" topLeftCell="A${congelar! + 1}" activePane="bottomLeft" state="frozen"/>'}'
      '</sheetView></sheetViews><sheetFormatPr defaultRowHeight="15"/>'
      '<cols>${[for (var c = 0; c < anchos.length; c++) '<col min="${c + 1}" max="${c + 1}" width="${anchos[c]}" customWidth="1"/>'].join()}</cols>'
      '<sheetData>$_filas</sheetData>'
      '${filtro == null ? '' : '<autoFilter ref="$filtro"/>'}'
      '<pageMargins left="0.4" right="0.4" top="0.5" bottom="0.5" header="0.3" footer="0.3"/>'
      '<pageSetup paperSize="9" orientation="${horizontal ? 'landscape' : 'portrait'}" fitToWidth="1" fitToHeight="0"/>'
      '<headerFooter><oddFooter>&amp;LLaboratorios Leti, S.A.V.&amp;RPágina &amp;P de &amp;N</oddFooter></headerFooter>'
      '${saltos.isEmpty ? '' : '<rowBreaks count="${saltos.length}" manualBreakCount="${saltos.length}">${saltos.map((f) => '<brk id="$f" max="16383" man="1"/>').join()}</rowBreaks>'}'
      '${dibujo ? '<drawing r:id="rId1"/>' : ''}</worksheet>';
}

const _estilos = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<numFmts count="3"><numFmt numFmtId="164" formatCode="dd/mm/yyyy hh:mm:ss"/><numFmt numFmtId="165" formatCode="0.0"/><numFmt numFmtId="166" formatCode="0.0%"/></numFmts>
<fonts count="7">
<font><sz val="10"/><color rgb="FF666666"/><name val="Calibri"/></font>
<font><b/><sz val="18"/><color rgb="FF003DA5"/><name val="Calibri"/></font>
<font><b/><sz val="10"/><color rgb="FF003DA5"/><name val="Calibri"/></font>
<font><b/><sz val="10"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
<font><sz val="10"/><color rgb="FFC8102E"/><name val="Calibri"/></font>
<font><b/><sz val="13"/><color rgb="FF003DA5"/><name val="Calibri"/></font>
<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
</fonts>
<fills count="5"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FF003DA5"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFEDEDED"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFC8102E"/></patternFill></fill></fills>
<borders count="2"><border/><border><left/><right/><top/><bottom style="thin"><color rgb="FFEDEDED"/></bottom><diagonal/></border></borders>
<cellStyleXfs count="1"><xf/></cellStyleXfs>
<cellXfs count="15">
<xf/>
<xf fontId="1" applyFont="1" applyAlignment="1"><alignment vertical="center"/></xf>
<xf fillId="3" applyFill="1"/>
<xf fontId="2" fillId="3" applyFont="1" applyFill="1"/>
<xf fontId="3" fillId="2" applyFont="1" applyFill="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>
<xf borderId="1" applyBorder="1" applyAlignment="1"><alignment vertical="top"/></xf>
<xf numFmtId="165" borderId="1" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment vertical="top"/></xf>
<xf numFmtId="164" borderId="1" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="top"/></xf>
<xf fontId="4" borderId="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment vertical="top"/></xf>
<xf numFmtId="165" fontId="4" borderId="1" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment vertical="top"/></xf>
<xf numFmtId="164" fontId="4" borderId="1" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="top"/></xf>
<xf borderId="1" applyBorder="1" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>
<xf fontId="5" applyFont="1"/>
<xf fontId="6" fillId="4" applyFont="1" applyFill="1" applyAlignment="1"><alignment vertical="center"/></xf>
<xf numFmtId="166" borderId="1" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment vertical="top"/></xf>
</cellXfs>
<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
</styleSheet>''';

Uint8List generarExcel(DatosReporte d) {
  final resumen = _hojaResumen(d);
  final hojas = [resumen, _hojaMediciones(d), _hojaAlarmas(d), _hojaAccesos(d)];

  // Una hoja por cámara, en orden cronológico, alimenta sus dos gráficas.
  final graficas = <String>[];
  for (final c in d.camaras) {
    final s = d.serie(c);
    if (s.isEmpty) continue;
    final h = _hojaSerie(c, s);
    hojas.add(h);
    final n = s.length + 1;
    graficas.add(_grafica('$c: temperatura (°C)', h.nombre, n, 1, s.map((l) => [l.temperatura, l.tMin, l.tMax])));
    graficas.add(_grafica('$c: humedad relativa (%)', h.nombre, n, 4, s.map((l) => [l.humedad, l.hMin, l.hMax])));
  }

  // En papel: dos gráficas junto al resumen y luego tres por página.
  final desde = resumen.fila + 2;
  resumen.saltos = [for (var i = 2; i < graficas.length; i += 3) desde - 2 + i * 17];

  final zip = Archive();
  void archivo(String ruta, String xml) {
    final b = utf8.encode(xml);
    zip.addFile(ArchiveFile(ruta, b.length, b));
  }

  const rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const cab = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  const rels = '$cab<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">';
  const ct = 'application/vnd.openxmlformats-officedocument';

  archivo('[Content_Types].xml',
      '$cab<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/><Default Extension="png" ContentType="image/png"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="$ct.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="$ct.spreadsheetml.styles+xml"/>'
      '<Override PartName="/xl/drawings/drawing1.xml" ContentType="$ct.drawing+xml"/>'
      '${[for (var i = 1; i <= hojas.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="$ct.spreadsheetml.worksheet+xml"/>'].join()}'
      '${[for (var i = 1; i <= graficas.length; i++) '<Override PartName="/xl/charts/chart$i.xml" ContentType="$ct.drawingml.chart+xml"/>'].join()}'
      '</Types>');
  archivo('_rels/.rels', '$rels<Relationship Id="rId1" Type="$rel/officeDocument" Target="xl/workbook.xml"/></Relationships>');
  archivo('xl/workbook.xml',
      '$cab<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="$rel"><sheets>'
      '${[for (var i = 1; i <= hojas.length; i++) '<sheet name="${_x(hojas[i - 1].nombre)}" sheetId="$i" r:id="rId$i"/>'].join()}</sheets>'
      '<definedNames>${[
        for (var i = 0; i < hojas.length; i++)
          if (hojas[i].filtro != null)
            '<definedName name="_xlnm._FilterDatabase" localSheetId="$i" hidden="1">\'${hojas[i].nombre}\'!${hojas[i].filtro!.replaceAllMapped(RegExp(r'([A-Z]+)(\d+)'), (m) => '\$${m[1]}\$${m[2]}')}</definedName>'
      ].join()}${[
        for (var i = 0; i < hojas.length; i++)
          if (hojas[i].congelar != null) '<definedName name="_xlnm.Print_Titles" localSheetId="$i">\'${hojas[i].nombre}\'!\$1:\$${hojas[i].congelar}</definedName>'
      ].join()}</definedNames></workbook>');
  archivo('xl/_rels/workbook.xml.rels',
      '$rels${[for (var i = 1; i <= hojas.length; i++) '<Relationship Id="rId$i" Type="$rel/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
      '<Relationship Id="rId${hojas.length + 1}" Type="$rel/styles" Target="styles.xml"/></Relationships>');
  archivo('xl/styles.xml', _estilos);
  for (var i = 0; i < hojas.length; i++) {
    archivo('xl/worksheets/sheet${i + 1}.xml', hojas[i].xml(i));
  }
  archivo('xl/worksheets/_rels/sheet1.xml.rels', '$rels<Relationship Id="rId1" Type="$rel/drawing" Target="../drawings/drawing1.xml"/></Relationships>');
  archivo('xl/drawings/drawing1.xml', _dibujo(d, graficas.length, desde));
  archivo('xl/drawings/_rels/drawing1.xml.rels',
      '$rels<Relationship Id="rId1" Type="$rel/image" Target="../media/logo.png"/>'
      '${[for (var i = 1; i <= graficas.length; i++) '<Relationship Id="rId${i + 1}" Type="$rel/chart" Target="../charts/chart$i.xml"/>'].join()}</Relationships>');
  for (var i = 0; i < graficas.length; i++) {
    archivo('xl/charts/chart${i + 1}.xml', graficas[i]);
  }
  zip.addFile(ArchiveFile('xl/media/logo.png', d.logo.length, d.logo));
  return Uint8List.fromList(ZipEncoder().encode(zip));
}

_Hoja _hojaResumen(DatosReporte d) {
  final h = _Hoja('Resumen', const [19, 17, 14, 14, 12, 12, 12, 13, 13])..dibujo = true;
  h.agregar([null, null, 'Reporte de estabilidad'], [_E.titulo], alto: 34);
  h.agregar([null, null, 'Temperatura y humedad relativa en cámaras de estabilidad. ${d.codigo}'], [_E.base], alto: 20);
  h.saltar();
  if (d.simulacion) {
    h.agregar(['Datos generados por la simulación 3D. No son mediciones de planta.', ...List.filled(8, null)], [_E.aviso], alto: 20);
  }
  for (final (k1, v1, k2, v2) in [
    ('Emitido por', d.usuario, 'Fecha de emisión', fechaHora(d.emitido)),
    ('Período', d.periodo, 'Contenido', '${d.vista}, ${d.lecturas.length} mediciones'),
    ('Origen', d.origen, 'Alarmas', '${d.alarmas.length}'),
  ]) {
    h.agregar([k1, v1, null, null, k2, null, v2, null, null], [_E.etiqueta, _E.valor, _E.valor, _E.valor, _E.etiqueta, _E.etiqueta, _E.valor]);
  }
  h.saltar();
  h.agregar(['Resumen por cámara'], [_E.seccion], alto: 20);
  h.agregar(['Cámara', 'Variable', 'Límite inferior', 'Límite superior', 'Mínimo', 'Promedio', 'Máximo', 'Mediciones', '% en rango'], [_E.cabecera], alto: 22);
  for (final c in d.camaras) {
    final p = d.parametros[c]!, r = Resumen.de(d.serie(c));
    const n = _E.decimal, t = _E.texto;
    h.agregar([c, 'Temperatura (°C)', p.tMin, p.tMax, r?.tMin, r?.tProm, r?.tMax, r?.total ?? 0, r == null ? null : r.cumplimiento / 100], [t, t, n, n, n, n, n, t, _E.porcentaje]);
    h.agregar([null, 'Humedad (%)', p.hMin, p.hMax, r?.hMin, r?.hProm, r?.hMax, null, null], [t, t, n, n, n, n, n, t, t]);
  }
  return h;
}

_Hoja _hojaMediciones(DatosReporte d) {
  final h = _Hoja('Mediciones', const [21, 20, 16, 14, 36])..congelar = 1;
  h.agregar(['Fecha y hora', 'Cámara', 'Temperatura (°C)', 'Humedad (%)', 'Condición'], [_E.cabecera], alto: 20);
  for (final l in d.lecturas) {
    h.agregar([_F(l.fecha), l.camara, l.temperatura, l.humedad, l.condicion],
        l.esAlerta ? [_E.fechaAlerta, _E.textoAlerta, _E.decimalAlerta, _E.decimalAlerta, _E.textoAlerta] : [_E.fecha, _E.texto, _E.decimal, _E.decimal, _E.texto]);
  }
  h.filtro = 'A1:E${max(h.fila, 2)}';
  return h;
}

_Hoja _hojaAlarmas(DatosReporte d) {
  final h = _Hoja('Alarmas', const [21, 18, 13, 13, 10, 13, 15, 40, 22, 30, 21, 21, 30, 21, 46])..congelar = 1..horizontal = true;
  h.agregar([
    'Inicio', 'Cámara', 'Variable', 'Dirección', 'Límite', 'Valor inicial', 'Valor extremo', 'Causa probable', 'Estado',
    'Atendida por', 'Atendida el', 'Normalizada el', 'Cerrada por', 'Cerrada el', 'Observación',
  ], [_E.cabecera], alto: 20);
  _F? f(DateTime? v) => v == null ? null : _F(v);
  for (final a in d.alarmas) {
    h.agregar([
      _F(a.abiertaEn), a.camara, a.nombreVariable, a.sentido, a.limite, a.valorInicial, a.valorExtremo, a.causa, a.estado,
      a.atendidaPor, f(a.atendidaEn), f(a.normalizadaEn), a.resueltaPor, f(a.resueltaEn), a.observacion,
    ], const [
      _E.fecha, _E.texto, _E.texto, _E.textoAlerta, _E.decimal, _E.decimal, _E.decimalAlerta, _E.parrafo, _E.parrafo,
      _E.parrafo, _E.fecha, _E.fecha, _E.parrafo, _E.fecha, _E.parrafo,
    ]);
  }
  h.filtro = 'A1:O${max(h.fila, 2)}';
  return h;
}

_Hoja _hojaAccesos(DatosReporte d) {
  final h = _Hoja('Accesos y puertas', const [21, 26, 34, 21, 16, 44])..congelar = 1..horizontal = true;
  h.agregar(['Fecha y hora', 'Evento', 'Persona o cámara', 'Cierre', 'Duración (min)', 'Personas en antesala'], [_E.cabecera], alto: 20);
  final filas = <(DateTime, List<Object?>)>[
    for (final a in d.accesos) (a.fecha, [_F(a.fecha), 'Biométrico: ${a.etiqueta.toLowerCase()}', a.nombre, null, null, null]),
    for (final p in d.puertas)
      (p.abiertaEn, [
        _F(p.abiertaEn), 'Puerta abierta', p.camara, p.cerradaEn == null ? 'Sigue abierta' : _F(p.cerradaEn!),
        p.cerradaEn == null ? null : p.cerradaEn!.difference(p.abiertaEn).inSeconds / 60, p.presentes.isEmpty ? 'Ninguna registrada' : p.presentes,
      ]),
  ]..sort((a, b) => b.$1.compareTo(a.$1));
  for (final (_, f) in filas) {
    h.agregar(f, const [_E.fecha, _E.texto, _E.texto, _E.fecha, _E.decimal, _E.parrafo]);
  }
  h.filtro = 'A1:F${max(h.fila, 2)}';
  return h;
}

_Hoja _hojaSerie(String camara, List<Lectura> s) {
  final h = _Hoja('Datos ${camara.replaceFirst('Cámara ', '')}', const [21, 15, 15, 15, 14, 15, 15])..congelar = 1;
  h.agregar(['Fecha y hora', 'Temperatura', 'Temp. mínima', 'Temp. máxima', 'Humedad', 'Hum. mínima', 'Hum. máxima'], [_E.cabecera], alto: 20);
  for (final l in s) {
    h.agregar([_F(l.fecha), l.temperatura, l.tMin, l.tMax, l.humedad, l.hMin, l.hMax], const [_E.fecha, _E.decimal]);
  }
  return h;
}

/// Gráfica de líneas nativa: la variable en azul y sus límites en rojo punteado.
String _grafica(String titulo, String hoja, int ultima, int col, Iterable<List<double>> datos) {
  final todos = datos.expand((v) => v).toList();
  final lo = todos.reduce(min), hi = todos.reduce(max), m = max((hi - lo) * 0.1, 0.5);
  String texto(int tam, String color, {bool negrita = false}) =>
      '<a:defRPr sz="$tam" b="${negrita ? 1 : 0}"><a:solidFill><a:srgbClr val="$color"/></a:solidFill></a:defRPr>';
  final series = StringBuffer();
  for (final (i, (nombre, color, ancho, trazo)) in const [
    ('Medición', '003DA5', 22225, ''), ('Límite inferior', 'C8102E', 12700, '<a:prstDash val="dash"/>'), ('Límite superior', 'C8102E', 12700, '<a:prstDash val="dash"/>'),
  ].indexed) {
    final c = _col(col + i);
    series.write('<c:ser><c:idx val="$i"/><c:order val="$i"/><c:tx><c:v>$nombre</c:v></c:tx>'
        '<c:spPr><a:ln w="$ancho" cap="rnd"><a:solidFill><a:srgbClr val="$color"/></a:solidFill>$trazo<a:round/></a:ln></c:spPr>'
        '<c:marker><c:symbol val="none"/></c:marker>'
        "<c:cat><c:numRef><c:f>'$hoja'!\$A\$2:\$A\$$ultima</c:f></c:numRef></c:cat>"
        "<c:val><c:numRef><c:f>'$hoja'!\$$c\$2:\$$c\$$ultima</c:f></c:numRef></c:val><c:smooth val=\"0\"/></c:ser>");
  }
  final linea = '<c:spPr><a:ln w="9525"><a:solidFill><a:srgbClr val="666666"/></a:solidFill></a:ln></c:spPr>';
  String tx(int tam) => '<c:txPr><a:bodyPr/><a:lstStyle/><a:p><a:pPr>${texto(tam, '666666')}</a:pPr><a:endParaRPr lang="es-VE"/></a:p></c:txPr>';
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<c:chartSpace xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
      '<c:roundedCorners val="0"/><c:chart><c:title><c:tx><c:rich><a:bodyPr/><a:lstStyle/><a:p><a:pPr>${texto(1200, '003DA5', negrita: true)}</a:pPr>'
      '<a:r><a:rPr lang="es-VE" sz="1200" b="1"><a:solidFill><a:srgbClr val="003DA5"/></a:solidFill></a:rPr><a:t>${_x(titulo)}</a:t></a:r></a:p></c:rich></c:tx><c:overlay val="0"/></c:title>'
      '<c:autoTitleDeleted val="0"/><c:plotArea><c:layout/>'
      '<c:lineChart><c:grouping val="standard"/><c:varyColors val="0"/>$series<c:marker val="1"/><c:axId val="111"/><c:axId val="222"/></c:lineChart>'
      '<c:catAx><c:axId val="111"/><c:scaling><c:orientation val="minMax"/></c:scaling><c:delete val="0"/><c:axPos val="b"/>'
      '<c:numFmt formatCode="dd/mm hh:mm" sourceLinked="0"/><c:majorTickMark val="out"/><c:minorTickMark val="none"/><c:tickLblPos val="low"/>$linea${tx(800)}'
      '<c:crossAx val="222"/><c:crosses val="autoZero"/><c:auto val="0"/><c:lblAlgn val="ctr"/><c:lblOffset val="100"/>'
      '<c:tickLblSkip val="${max(1, (ultima - 1) ~/ 7)}"/><c:tickMarkSkip val="${max(1, (ultima - 1) ~/ 7)}"/><c:noMultiLvlLbl val="1"/></c:catAx>'
      '<c:valAx><c:axId val="222"/><c:scaling><c:orientation val="minMax"/><c:max val="${(hi + m).ceil()}"/><c:min val="${(lo - m).floor()}"/></c:scaling><c:delete val="0"/><c:axPos val="l"/>'
      '<c:majorGridlines><c:spPr><a:ln w="6350"><a:solidFill><a:srgbClr val="EDEDED"/></a:solidFill></a:ln></c:spPr></c:majorGridlines>'
      '<c:numFmt formatCode="0" sourceLinked="0"/><c:majorTickMark val="none"/><c:minorTickMark val="none"/><c:tickLblPos val="nextTo"/>$linea${tx(800)}'
      '<c:crossAx val="111"/><c:crosses val="autoZero"/><c:crossBetween val="midCat"/></c:valAx></c:plotArea>'
      '<c:legend><c:legendPos val="b"/><c:overlay val="0"/>${tx(900)}</c:legend><c:plotVisOnly val="1"/><c:dispBlanksAs val="gap"/></c:chart>'
      '<c:spPr><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill><a:ln w="9525"><a:solidFill><a:srgbClr val="EDEDED"/></a:solidFill></a:ln></c:spPr></c:chartSpace>';
}

String _dibujo(DatosReporte d, int graficas, int desde) {
  // Tamaño del PNG (cabecera IHDR) para conservar la proporción del logo.
  final b = ByteData.sublistView(d.logo);
  final razon = b.getUint32(20) / b.getUint32(16);
  const anchoLogo = 1700000;
  final r = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<xdr:oneCellAnchor><xdr:from><xdr:col>0</xdr:col><xdr:colOff>60000</xdr:colOff><xdr:row>0</xdr:row><xdr:rowOff>60000</xdr:rowOff></xdr:from>'
      '<xdr:ext cx="$anchoLogo" cy="${(anchoLogo * razon).round()}"/><xdr:pic><xdr:nvPicPr><xdr:cNvPr id="2" name="Logo Grupo Leti" descr="Logo de Grupo Leti"/><xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr>'
      '<xdr:blipFill><a:blip r:embed="rId1"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill><xdr:spPr><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/></xdr:oneCellAnchor>');
  for (var i = 0; i < graficas; i++) {
    final f = desde - 1 + i * 17;
    r.write('<xdr:twoCellAnchor><xdr:from><xdr:col>0</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>$f</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>'
        '<xdr:to><xdr:col>8</xdr:col><xdr:colOff>880000</xdr:colOff><xdr:row>${f + 16}</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to>'
        '<xdr:graphicFrame macro=""><xdr:nvGraphicFramePr><xdr:cNvPr id="${i + 3}" name="Gráfica ${i + 1}"/><xdr:cNvGraphicFramePr/></xdr:nvGraphicFramePr>'
        '<xdr:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/></xdr:xfrm><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart">'
        '<c:chart xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" r:id="rId${i + 2}"/></a:graphicData></a:graphic></xdr:graphicFrame><xdr:clientData/></xdr:twoCellAnchor>');
  }
  return '$r</xdr:wsDr>';
}
