import 'dart:math';
import 'dart:typed_data';

import '../modelos.dart';

/// Todo lo que necesitan los reportes, ya filtrado. Sin dependencias del navegador.
class DatosReporte {
  final List<Lectura> lecturas; // de la más reciente a la más antigua
  final List<Alarma> alarmas;
  final List<Acceso> accesos;
  final List<EventoPuerta> puertas;
  final Map<String, Parametro> parametros;
  final List<String> camaras;
  final String usuario, periodo, vista;
  final bool simulacion;
  final DateTime emitido;
  final Uint8List logo;
  final ByteData letra, letraNegrita; // para el PDF
  const DatosReporte({
    required this.lecturas, required this.alarmas, required this.accesos, required this.puertas,
    required this.parametros, required this.camaras, required this.usuario, required this.periodo,
    required this.vista, required this.simulacion, required this.emitido, required this.logo,
    required this.letra, required this.letraNegrita,
  });

  /// En orden cronológico.
  List<Lectura> serie(String camara) => lecturas.where((l) => l.camara == camara).toList().reversed.toList();
  String get origen => simulacion ? 'SIMULACIÓN - no son datos de planta' : 'Dataloggers de planta';
  String get codigo {
    final v = aHoraVenezuela(emitido);
    String d(int n) => n.toString().padLeft(2, '0');
    return 'EST-${v.year}${d(v.month)}${d(v.day)}-${d(v.hour)}${d(v.minute)}${d(v.second)}';
  }
}

class Resumen {
  final int total, fuera;
  final double tMin, tMax, tProm, hMin, hMax, hProm;
  const Resumen._(this.total, this.fuera, this.tMin, this.tMax, this.tProm, this.hMin, this.hMax, this.hProm);

  static Resumen? de(List<Lectura> s) {
    if (s.isEmpty) return null;
    final t = s.map((l) => l.temperatura), h = s.map((l) => l.humedad);
    double prom(Iterable<double> v) => v.reduce((a, b) => a + b) / s.length;
    return Resumen._(s.length, s.where((l) => l.esAlerta).length, t.reduce(min), t.reduce(max), prom(t),
        h.reduce(min), h.reduce(max), prom(h));
  }

  double get cumplimiento => 100 * (total - fuera) / total;
}

/// Reduce una serie larga conservando los extremos de cada tramo, para no ocultar picos.
List<Lectura> reducir(List<Lectura> s, double Function(Lectura) valor, int maximo) {
  if (s.length <= maximo) return s;
  final tramo = s.length / (maximo / 2);
  final r = <Lectura>[];
  for (var i = 0.0; i < s.length; i += tramo) {
    final parte = s.sublist(i.floor(), min(s.length, max(i.floor() + 1, (i + tramo).floor())));
    var a = 0, b = 0;
    for (var k = 1; k < parte.length; k++) {
      if (valor(parte[k]) < valor(parte[a])) a = k;
      if (valor(parte[k]) > valor(parte[b])) b = k;
    }
    r.add(parte[min(a, b)]);
    if (a != b) r.add(parte[max(a, b)]);
  }
  return r;
}
