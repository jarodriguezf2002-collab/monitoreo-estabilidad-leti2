import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monitoreo_estabilidad/modelos.dart';
import 'package:monitoreo_estabilidad/reportes/datos_reporte.dart';
import 'package:monitoreo_estabilidad/reportes/reporte_excel.dart';
import 'package:monitoreo_estabilidad/reportes/reporte_pdf.dart';

/// Con la variable MUESTRAS se guardan los archivos en esa carpeta para revisarlos a la vista,
/// y se usa MUESTRAS/lecturas.json si existe.
DatosReporte datos({int? n, bool simulacion = false}) {
  final carpeta = Platform.environment['MUESTRAS'];
  final f = File('$carpeta/lecturas.json');
  final json = n == null && carpeta != null && f.existsSync()
      ? jsonDecode(f.readAsStringSync()) as List
      : [
          for (var i = 0; i < (n ?? 60); i++)
            {'id': i, 'camara': kCamaras[i % 2], 'fecha': DateTime.utc(2026, 12, 1).subtract(Duration(minutes: i)).toIso8601String(), 'temperatura': (i % 2 == 0 ? 30 : 40) + (i % 23 == 0 ? 4 : i % 3 * 0.3), 'humedad': 75 - (i % 31 == 0 ? 9 : 0)},
        ];
  return DatosReporte(
    lecturas: [for (final j in json) Lectura.fromJson(j as Map<String, dynamic>)],
    alarmas: [
      Alarma.fromJson({
        'id': 1, 'nivel': 2, 'camara': kNatural, 'variable': 'temperatura', 'direccion': 'abajo', 'limite': 28, 'valor_inicial': 27.8, 'valor_extremo': 26.1,
        'abierta_en': '2026-12-02T14:00:00Z', 'nivel_en': '2026-12-02T14:10:00Z', 'atendida_en': '2026-12-02T14:12:00Z', 'atendida_por': 'Ana (ana@x)',
        'normalizada_en': '2026-12-02T14:30:00Z', 'resuelta_en': '2026-12-02T14:40:00Z', 'resuelta_por': 'Ana (ana@x)', 'origen': 'sensor',
        'observacion': 'La puerta quedó abierta durante la carga de lotes <A&B> "urgentes" → se cerró.',
        'causa_probable': 'Puerta de la cámara abierta a las 10:01:12 (seguía abierta al dispararse la alarma). Personas en antesala: Ana.',
      }),
    ],
    accesos: [Acceso.fromJson({'nombre': 'Ana', 'tipo': 'entrada', 'fecha': '2026-12-02T13:59:00Z'})],
    puertas: [EventoPuerta.fromJson({'camara': kNatural, 'presentes': 'Ana', 'abierta_en': '2026-12-02T14:01:12Z', 'cerrada_en': '2026-12-02T14:15:00Z'})],
    parametros: Parametro.originales, camaras: kCamaras, usuario: 'Usuario de prueba (prueba@ejemplo.com)', periodo: 'Todo el histórico',
    vista: 'Todos los eventos', simulacion: simulacion, emitido: DateTime.utc(2026, 12, 29, 12),
    logo: File('assets/logo_leti.png').readAsBytesSync(),
    letra: File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync().buffer.asByteData(),
    letraNegrita: File('assets/fonts/Roboto-Bold.ttf').readAsBytesSync().buffer.asByteData(),
  );
}

void guardar(String nombre, Uint8List b) {
  final c = Platform.environment['MUESTRAS'];
  if (c != null) File('$c/$nombre').writeAsBytesSync(b);
}

void main() {
  test('RNF-04: una fecha sin zona es UTC y se muestra en hora de Venezuela', () {
    expect(fechaHora(leerFecha('2026-12-02T14:25:15.1')), '02/12/2026 10:25:15');
    expect(fechaHora(leerFecha('2026-12-02 01:00:00+00:00')), '01/12/2026 21:00:00');
  });

  test('RF-01/11: extremos dentro de rango y dirección de la desviación', () {
    Lectura l(double t, double h) => Lectura.fromJson({'camara': kNatural, 'temperatura': t, 'humedad': h, 'fecha': '2026-01-01'});
    expect(l(32, 80).condicion, 'Normal');
    expect(l(28, 70).esAlerta, false);
    expect(l(32.1, 69).condicion, 'Temp. por arriba / Hum. por debajo');
  });

  test('Reducir una serie conserva los picos', () {
    final s = datos(n: 9000).serie(kNatural);
    final r = reducir(s, (l) => l.temperatura, 400);
    expect(r.length, lessThanOrEqualTo(402));
    expect(r.map((l) => l.temperatura).reduce((a, b) => a > b ? a : b), s.map((l) => l.temperatura).reduce((a, b) => a > b ? a : b));
  });

  test('RF-40: PDF válido, también vacío, con caracteres raros y con miles de filas', () async {
    final b = await generarPdf(datos());
    guardar('reporte.pdf', b);
    expect(latin1.decode(b.sublist(0, 5)), '%PDF-');
    expect((await generarPdf(datos(n: 0))).length, greaterThan(1000));
    expect((await generarPdf(datos(n: 1, simulacion: true))).length, greaterThan(1000));
    expect((await generarPdf(datos(n: 6000))).length, greaterThan(1000));
  });

  test('RF-41: Excel con logo y 4 gráficas nativas', () {
    final b = generarExcel(datos());
    guardar('reporte.xlsx', b);
    final z = ZipDecoder().decodeBytes(b);
    expect(z.files.where((f) => f.name.startsWith('xl/charts/')).length, 4);
    expect(z.findFile('xl/media/logo.png'), isNotNull);
    final hoja = utf8.decode(z.findFile('xl/worksheets/sheet3.xml')!.content as List<int>);
    expect(hoja, contains('&lt;A&amp;B&gt;'));
    guardar('vacio.xlsx', generarExcel(datos(n: 0, simulacion: true)));
  });
}
