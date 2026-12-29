// Modelos de datos. Sin dependencias del navegador, para poder probarlos.

const String kNatural = 'Cámara Natural';
const String kAcelerada = 'Cámara Acelerada';
const List<String> kCamaras = [kNatural, kAcelerada];

double _num(Object? v, [double def = 0]) => v is num ? v.toDouble() : double.tryParse('$v') ?? def;

/// Venezuela usa UTC-4 todo el año. Se fija aquí para que un equipo mal configurado no altere las horas.
DateTime aHoraVenezuela(DateTime f) => f.toUtc().subtract(const Duration(hours: 4));

/// Interpreta una fecha del servidor. Sin zona explícita es UTC (así guarda `mediciones`).
DateTime leerFecha(Object? v) {
  final t = '$v'.trim().replaceFirst(' ', 'T');
  final conZona = RegExp(r'(Z|[+-]\d{2}(:?\d{2})?)$').hasMatch(t);
  return DateTime.tryParse(conZona ? t : '${t}Z') ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

DateTime? _fechaONull(Object? v) => v == null ? null : leerFecha(v);

String _2(int n) => n.toString().padLeft(2, '0');
String fechaHora(DateTime f) {
  final v = aHoraVenezuela(f);
  return '${_2(v.day)}/${_2(v.month)}/${v.year} ${_2(v.hour)}:${_2(v.minute)}:${_2(v.second)}';
}

String fechaCorta(DateTime f) {
  final v = aHoraVenezuela(f);
  return '${_2(v.day)}/${_2(v.month)} ${_2(v.hour)}:${_2(v.minute)}';
}

String soloFecha(DateTime d) => '${_2(d.day)}/${_2(d.month)}/${d.year}';

String duracion(Duration d) {
  if (d.inHours > 0) return '${d.inHours} h ${d.inMinutes % 60} min';
  if (d.inMinutes > 0) return '${d.inMinutes} min ${d.inSeconds % 60} s';
  return '${d.inSeconds < 0 ? 0 : d.inSeconds} s';
}

class Parametro {
  final String camara;
  final double tempNominal, tempTol, humNominal, humTol;
  final String actualizadoPor;
  final DateTime? actualizadoEn;
  const Parametro(this.camara, this.tempNominal, this.tempTol, this.humNominal, this.humTol,
      {this.actualizadoPor = 'Valores originales', this.actualizadoEn});

  /// Valores originales (lámina 3 de la presentación).
  static const originales = {
    kNatural: Parametro(kNatural, 30, 2, 75, 5),
    kAcelerada: Parametro(kAcelerada, 40, 2, 75, 5),
  };

  factory Parametro.fromJson(Map<String, dynamic> j) => Parametro(
        '${j['camara']}', _num(j['temp_nominal']), _num(j['temp_tol']), _num(j['hum_nominal']), _num(j['hum_tol']),
        actualizadoPor: '${j['actualizado_por'] ?? ''}',
        actualizadoEn: _fechaONull(j['actualizado_en']),
      );

  double get tMin => tempNominal - tempTol;
  double get tMax => tempNominal + tempTol;
  double get hMin => humNominal - humTol;
  double get hMax => humNominal + humTol;
}

class Lectura {
  final int id;
  final String camara;
  final DateTime fecha;
  final double temperatura, humedad;

  /// Límites vigentes cuando se tomó la lectura (RF-04).
  final double tMin, tMax, hMin, hMax;
  const Lectura({
    required this.id, required this.camara, required this.fecha, required this.temperatura, required this.humedad,
    required this.tMin, required this.tMax, required this.hMin, required this.hMax,
  });

  factory Lectura.fromJson(Map<String, dynamic> j) {
    final camara = '${j['camara'] ?? kNatural}';
    final p = Parametro.originales[camara] ?? Parametro.originales[kNatural]!;
    return Lectura(
      id: (j['id'] as num?)?.toInt() ?? 0,
      camara: camara,
      fecha: leerFecha(j['fecha']),
      temperatura: _num(j['temperatura']),
      humedad: _num(j['humedad']),
      tMin: _num(j['t_min'], p.tMin), tMax: _num(j['t_max'], p.tMax),
      hMin: _num(j['h_min'], p.hMin), hMax: _num(j['h_max'], p.hMax),
    );
  }

  bool get tempFuera => temperatura < tMin || temperatura > tMax;
  bool get humFuera => humedad < hMin || humedad > hMax;
  bool get esAlerta => tempFuera || humFuera;

  /// Dirección de la desviación (RF-11), por ejemplo "Temp. por arriba".
  String get condicion {
    if (!esAlerta) return 'Normal';
    return [
      if (tempFuera) 'Temp. por ${temperatura > tMax ? 'arriba' : 'debajo'}',
      if (humFuera) 'Hum. por ${humedad > hMax ? 'arriba' : 'debajo'}',
    ].join(' / ');
  }
}

class Notificacion {
  final int nivel;
  final String tipo, estado, detalle;
  final DateTime fecha;
  Notificacion.fromJson(Map<String, dynamic> j)
      : nivel = (j['nivel'] as num).toInt(), tipo = '${j['tipo']}', estado = '${j['estado']}',
        detalle = '${j['detalle'] ?? ''}', fecha = leerFecha(j['fecha']);
}

class Alarma {
  final int id, nivel;
  final String camara, variable, direccion, causa, origen;
  final double limite, valorInicial, valorExtremo;
  final DateTime abiertaEn, nivelEn;
  final DateTime? atendidaEn, normalizadaEn, resueltaEn;
  final String? atendidaPor, resueltaPor, observacion;
  final List<Notificacion> notificaciones;

  Alarma.fromJson(Map<String, dynamic> j)
      : id = (j['id'] as num).toInt(), nivel = (j['nivel'] as num).toInt(),
        camara = '${j['camara']}', variable = '${j['variable']}', direccion = '${j['direccion']}',
        causa = '${j['causa_probable'] ?? ''}', origen = '${j['origen']}',
        limite = _num(j['limite']), valorInicial = _num(j['valor_inicial']), valorExtremo = _num(j['valor_extremo']),
        abiertaEn = leerFecha(j['abierta_en']), nivelEn = leerFecha(j['nivel_en']),
        atendidaEn = _fechaONull(j['atendida_en']), normalizadaEn = _fechaONull(j['normalizada_en']),
        resueltaEn = _fechaONull(j['resuelta_en']),
        atendidaPor = j['atendida_por'] as String?, resueltaPor = j['resuelta_por'] as String?,
        observacion = j['observacion'] as String?,
        notificaciones = [
          for (final n in (j['notificaciones'] as List? ?? const [])) Notificacion.fromJson(n as Map<String, dynamic>),
        ];

  bool get porArriba => direccion == 'arriba';
  String get unidad => variable == 'temperatura' ? '°C' : '%';
  String get nombreVariable => variable == 'temperatura' ? 'Temperatura' : 'Humedad';
  String get sentido => porArriba ? 'Por arriba' : 'Por debajo';
  bool get escalando => atendidaEn == null && normalizadaEn == null;

  String get estado => resueltaEn != null
      ? 'Cerrada'
      : normalizadaEn != null
          ? 'Normalizada, falta observación'
          : atendidaEn != null
              ? 'En atención'
              : 'Sin atender';

  static const gruposPorNivel = ['', 'Técnicos', 'Técnicos y Supervisores', 'Técnicos, Supervisores y Jefes'];
  String get grupos => gruposPorNivel[nivel];
}

class Acceso {
  final String nombre, tipo;
  final DateTime fecha;
  Acceso.fromJson(Map<String, dynamic> j) : nombre = '${j['nombre']}', tipo = '${j['tipo']}', fecha = leerFecha(j['fecha']);
  String get etiqueta => const {'entrada': 'Entrada', 'salida': 'Salida', 'denegado': 'Acceso denegado'}[tipo] ?? tipo;
}

class EventoPuerta {
  final String camara, presentes;
  final DateTime abiertaEn;
  final DateTime? cerradaEn;
  EventoPuerta.fromJson(Map<String, dynamic> j)
      : camara = '${j['camara']}', presentes = '${j['presentes'] ?? ''}',
        abiertaEn = leerFecha(j['abierta_en']), cerradaEn = _fechaONull(j['cerrada_en']);
}

class Auditoria {
  final DateTime fecha;
  final String usuario, accion, entidad, motivo;
  final Object? anterior, nuevo;
  Auditoria.fromJson(Map<String, dynamic> j)
      : fecha = leerFecha(j['fecha']), usuario = '${j['usuario']}', accion = '${j['accion']}',
        entidad = '${j['entidad']}', motivo = '${j['motivo'] ?? ''}', anterior = j['anterior'], nuevo = j['nuevo'];

  String get cambio {
    if (accion == 'generar mediciones') return 'Una medición al azar por cámara';
    if (accion == 'atender') return ''; // la fecha ya está en su columna
    String p(Object? v) {
      if (v is Map && v['temp_nominal'] != null) {
        return '${v['temp_nominal']} ± ${v['temp_tol']} °C, ${v['hum_nominal']} ± ${v['hum_tol']} %';
      }
      if (v is Map) return v.values.whereType<Object>().join(', ');
      return v == null ? '' : '$v';
    }

    final a = p(anterior), n = p(nuevo);
    return a.isEmpty ? n : 'De $a a $n';
  }
}
