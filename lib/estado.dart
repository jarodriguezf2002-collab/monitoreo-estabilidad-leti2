import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'api.dart';
import 'config.dart';
import 'modelos.dart';
import 'sesion_microsoft.dart';
import 'web_util.dart';

class Usuario {
  final String nombre, correo, rol;
  const Usuario(this.nombre, this.correo, this.rol);
  factory Usuario.fromJson(Map<String, dynamic> j) => Usuario('${j['nombre']}', '${j['correo']}', '${j['rol']}');

  String get etiqueta => correo.isEmpty ? nombre : '$nombre ($correo)';
  bool get puedeOperar => rol != 'lector';
  bool get puedeConfigurar => const {'supervisor', 'jefe', 'administrador'}.contains(rol);
  bool get esAdministrador => rol == 'administrador';
  String get nombreRol => nombresRol[rol] ?? rol;

  static const nombresRol = {
    'lector': 'Lector', 'tecnico': 'Técnico', 'supervisor': 'Supervisor', 'jefe': 'Jefe', 'administrador': 'Administrador',
  };
}

const kSensor = 'sensor', kSimulacion = 'simulacion';

/// Más lecturas que estas harían lento el panel; se avisa y se invita a filtrar por fecha.
const kMaxPanel = 5000, kMaxReporte = 20000;

class EstadoApp extends ChangeNotifier {
  // Sesión
  Api? api; // nulo: servidor sin publicar, modo de solo lectura
  Usuario? usuario;
  bool iniciando = true, demo = false, hayServidor = false;
  String? errorIngreso;

  // Datos del origen elegido
  String origen = kSensor;
  bool cargando = false, conectado = true, truncado = false;
  DateTime? actualizado;
  Map<String, Parametro> parametros = {...Parametro.originales};
  List<Lectura> lecturas = [];
  Map<String, Lectura> ultimas = {};
  List<Alarma> activas = [], alarmas = [];
  List<Acceso> accesos = [];
  List<EventoPuerta> puertasAbiertas = [], puertas = [];
  String presentes = '';
  List<String> avisos = [];
  double minutos = 10, minutosSim = 10;
  int alarmasPlanta = 0; // sin atender en planta, aunque se esté viendo la simulación

  // Filtro por fecha (días de Venezuela)
  DateTime? desde, hasta;

  final marco = MarcoSimulacion();
  Timer? _reloj;
  Duration _desfase = Duration.zero;
  bool _consultando = false;
  int _vuelta = 0, _ultimoId = 0, _generacion = 0;
  String _firma = '';

  DateTime get ahora => DateTime.now().toUtc().add(_desfase);
  bool get esSimulacion => origen == kSimulacion;
  double get minutosEscalamiento => esSimulacion ? minutosSim : minutos;

  void alternarTema() {
    Tono.oscuro = !Tono.oscuro;
    guardarPreferencia(kClaveTema, Tono.oscuro ? 'oscuro' : 'claro');
    notifyListeners();
  }

  // ---------- Sesión ----------
  Future<void> iniciar() async {
    try {
      final idToken = await SesionMicrosoft.procesarRetorno();
      final a = Api(direccionApi);
      try {
        final s = await a.leer('/salud');
        hayServidor = s is Map && s['ok'] == true;
        demo = hayServidor && s['demo'] == true;
      } on ErrorApi {
        hayServidor = false;
      }
      if (idToken != null) {
        await _entrarConMicrosoft(a, idToken);
      } else {
        await _recuperar(a);
      }
    } catch (e) {
      errorIngreso = '$e'.replaceFirst('Exception: ', '');
    }
    iniciando = false;
    notifyListeners();
  }

  Future<void> _entrarConMicrosoft(Api a, String idToken) async {
    if (hayServidor) {
      try {
        await _abrir(a, await a.enviar('/sesion', {'id_token': idToken}) as Map<String, dynamic>);
        return;
      } on ErrorApi catch (e) {
        if (e.estado != 503) rethrow; // 503: el servidor aún no tiene Entra configurado
      }
    }
    final d = SesionMicrosoft.datos(idToken);
    final u = {'nombre': '${d['name'] ?? 'Operador LETI'}', 'correo': '${d['preferred_username'] ?? ''}', 'rol': 'lector'};
    guardarSesion('leti_solo_lectura', jsonEncode(u));
    _empezar(null, Usuario.fromJson(u));
  }

  Future<void> _recuperar(Api a) async {
    final g = leerSesion('leti_api');
    if (g != null && hayServidor) {
      a.token = '${(jsonDecode(g) as Map)['token']}';
      try {
        _empezar(a, Usuario.fromJson(await a.leer('/yo') as Map<String, dynamic>));
      } on ErrorApi catch (e) {
        guardarSesion('leti_api', null);
        errorIngreso = e.mensaje;
      }
      return;
    }
    final s = leerSesion('leti_solo_lectura');
    if (s != null) _empezar(null, Usuario.fromJson(jsonDecode(s) as Map<String, dynamic>));
  }

  Future<void> ingresarDemo(String rol) async {
    errorIngreso = null;
    try {
      final a = Api(direccionApi);
      await _abrir(a, await a.enviar('/sesion', {'rol': rol}) as Map<String, dynamic>);
    } catch (e) {
      errorIngreso = '$e';
    }
    notifyListeners();
  }

  Future<void> _abrir(Api a, Map<String, dynamic> s) async {
    a.token = '${s['token']}';
    // La simulación lee esta clave para hablar con la misma API (mismo sitio).
    guardarSesion('leti_api', jsonEncode({'url': a.url, 'token': a.token}));
    _empezar(a, Usuario.fromJson(s));
  }

  void _empezar(Api? a, Usuario u) {
    api = a;
    usuario = u;
    errorIngreso = null;
    _reloj?.cancel();
    _reloj = Timer.periodic(const Duration(seconds: 2), (_) => consultar());
    if (a != null) cargarConfiguracion();
    recargar();
  }

  void salir([String? motivo]) {
    _reloj?.cancel();
    marco.cerrar();
    for (final k in ['leti_api', 'leti_solo_lectura', 'leti_sim', 'leti_instancia']) {
      guardarSesion(k, null);
    }
    _generacion++;
    api = null;
    usuario = null;
    errorIngreso = motivo;
    origen = kSensor;
    desde = hasta = null;
    _vaciar();
    notifyListeners();
  }

  // ---------- Datos ----------
  void _vaciar() {
    lecturas = [];
    ultimas = {};
    activas = [];
    alarmas = [];
    accesos = [];
    puertas = [];
    puertasAbiertas = [];
    presentes = '';
    truncado = false;
    _ultimoId = 0;
    _firma = '';
  }

  void elegirOrigen(String o) {
    if (o == origen) return;
    origen = o;
    recargar();
  }

  void filtrarFechas(DateTime? d, DateTime? h) {
    desde = d;
    hasta = h;
    recargar();
  }

  /// Límites del filtro en UTC. `hasta` incluye el día completo.
  static DateTime? _inicioDia(DateTime? d, [int mas = 0]) => d == null ? null : DateTime.utc(d.year, d.month, d.day + mas, 4);
  Map<String, String?> _filtro([Map<String, String?> mas = const {}]) => {
        'origen': origen,
        'desde': _inicioDia(desde)?.toIso8601String(),
        'hasta': _inicioDia(hasta, 1)?.toIso8601String(),
        ...mas,
      };

  Future<void> recargar() async {
    final g = ++_generacion;
    _vaciar();
    cargando = true;
    notifyListeners();
    try {
      final a = api;
      if (a == null) {
        await _cargarPublicas(g);
      } else {
        final l = await a.lista('/lecturas', Lectura.fromJson, _filtro({'limite': '$kMaxPanel'}));
        if (g != _generacion) return;
        lecturas = l;
        truncado = l.length >= kMaxPanel;
        _ultimoId = l.fold(0, (m, x) => x.id > m ? x.id : m);
      }
      if (g != _generacion) return;
      cargando = false;
      _consultando = false;
      await consultar();
    } catch (e) {
      if (g == _generacion) _fallo(e);
    } finally {
      if (g == _generacion) {
        cargando = false;
        notifyListeners();
      }
    }
  }

  Future<void> _cargarPublicas(int g) async {
    final todas = [for (final j in await leerMedicionesPublicas()) Lectura.fromJson(j)]..sort((a, b) => b.fecha.compareTo(a.fecha));
    if (g != _generacion) return;
    ultimas = {for (final l in todas.reversed) l.camara: l};
    final d = _inicioDia(desde), h = _inicioDia(hasta, 1);
    lecturas = todas.where((l) => (d == null || !l.fecha.isBefore(d)) && (h == null || l.fecha.isBefore(h))).toList();
    actualizado = DateTime.now().toUtc();
    conectado = true;
  }

  void _fallo(Object e) {
    if (e is ErrorApi && e.estado == 401) return salir('Tu sesión venció. Ingresa de nuevo.');
    conectado = false;
    notifyListeners();
  }

  /// Consulta periódica: estado actual, lecturas nuevas e historial cuando algo cambió.
  Future<void> consultar() async {
    final a = api, g = _generacion;
    if (usuario == null || _consultando || cargando) return;
    _vuelta++;
    if (a == null) {
      if (_vuelta % 15 != 0) return; // cada 30 s
      try {
        await _cargarPublicas(g);
        notifyListeners();
      } catch (e) {
        _fallo(e);
      }
      return;
    }
    _consultando = true;
    try {
      final e = await a.leer('/estado', {'origen': origen}) as Map<String, dynamic>;
      if (g != _generacion) return;
      _desfase = leerFecha(e['ahora']).difference(DateTime.now().toUtc());
      parametros = {for (final p in e['parametros'] as List) '${p['camara']}': Parametro.fromJson(p as Map<String, dynamic>)};
      ultimas = {for (final l in e['ultimas'] as List) '${l['camara']}': Lectura.fromJson(l as Map<String, dynamic>)};
      activas = [for (final x in e['alarmas'] as List) Alarma.fromJson(x as Map<String, dynamic>)];
      puertasAbiertas = [for (final x in e['puertas'] as List) EventoPuerta.fromJson(x as Map<String, dynamic>)];
      presentes = '${e['presentes'] ?? ''}';
      avisos = [for (final x in e['avisos'] as List) '$x'];
      conectado = true;
      actualizado = ahora;
      if (origen == kSensor) {
        alarmasPlanta = activas.where((x) => x.escalando).length;
      } else if (_vuelta % 5 == 0) {
        final s = await a.leer('/estado', {'origen': kSensor}) as Map<String, dynamic>;
        alarmasPlanta = (s['alarmas'] as List).where((x) => x['atendida_en'] == null && x['normalizada_en'] == null).length;
      }

      if ((e['ultima_lectura'] as num) > _ultimoId) {
        final n = await a.lista('/lecturas', Lectura.fromJson, _filtro({'despues': '$_ultimoId', 'limite': '$kMaxPanel'}));
        if (g != _generacion) return;
        _ultimoId = (e['ultima_lectura'] as num).toInt();
        for (final l in n) {
          if (l.id > _ultimoId) _ultimoId = l.id;
        }
        lecturas = [...n, ...lecturas];
        if (lecturas.length > kMaxPanel) {
          lecturas = lecturas.sublist(0, kMaxPanel);
          truncado = true;
        }
      }

      final firma = jsonEncode([
        for (final x in e['alarmas'] as List) [x['id'], x['nivel'], x['atendida_en'], x['normalizada_en'], (x['notificaciones'] as List).map((n) => n['estado']).toList()],
        [for (final x in e['puertas'] as List) x['id']],
        presentes,
      ]);
      if (firma != _firma || _vuelta % 8 == 0) {
        final (al, ac, pu) = await historial(500);
        if (g != _generacion) return;
        alarmas = al;
        accesos = ac;
        puertas = pu;
        _firma = firma;
      }
      notifyListeners();
    } catch (e) {
      if (g == _generacion) _fallo(e);
    } finally {
      if (g == _generacion) _consultando = false;
    }
  }

  Future<(List<Alarma>, List<Acceso>, List<EventoPuerta>)> historial(int limite) async {
    final a = api!, f = _filtro({'limite': '$limite'});
    final r = await Future.wait<Object>([
      a.lista('/alarmas', Alarma.fromJson, f), a.lista('/accesos', Acceso.fromJson, f), a.lista('/puertas', EventoPuerta.fromJson, f),
    ]);
    return (r[0] as List<Alarma>, r[1] as List<Acceso>, r[2] as List<EventoPuerta>);
  }

  /// Lecturas para un reporte: vuelve a consultar con un límite mayor que el del panel.
  Future<List<Lectura>> lecturasReporte() async =>
      api == null ? lecturas : await api!.lista('/lecturas', Lectura.fromJson, _filtro({'limite': '$kMaxReporte'}));

  Future<void> cargarConfiguracion() async {
    try {
      final c = await api!.leer('/configuracion') as Map<String, dynamic>;
      minutos = (c['minutos_escalamiento'] as num? ?? 10).toDouble();
      minutosSim = (c['minutos_escalamiento_sim'] as num? ?? 10).toDouble();
      notifyListeners();
    } on ErrorApi {
      // Quedan los valores por defecto; la consulta periódica muestra la falta de conexión.
    }
  }

  /// Ejecuta una acción del usuario y refresca. Devuelve el mensaje de error, o nulo si salió bien.
  Future<String?> hacer(Future<dynamic> Function(Api) accion) async {
    final a = api;
    if (a == null) return 'El servidor de alarmas aún no está publicado: la aplicación está en modo de solo lectura.';
    try {
      await accion(a);
      _firma = '';
      await consultar();
      return null;
    } on ErrorApi catch (e) {
      if (e.estado == 401) salir('Tu sesión venció. Ingresa de nuevo.');
      return e.mensaje;
    }
  }

  /// Tiempo que falta para que la alarma suba de nivel, o nulo si ya no escala.
  Duration? faltaPara(Alarma a) {
    if (!a.escalando || a.nivel >= 3) return null;
    final m = a.origen == kSimulacion ? minutosSim : minutos;
    final d = a.nivelEn.add(Duration(seconds: (m * 60).round())).difference(ahora);
    return d.isNegative ? Duration.zero : d;
  }
}

class Ambito extends InheritedNotifier<EstadoApp> {
  const Ambito({super.key, required EstadoApp estado, required super.child}) : super(notifier: estado);
  static EstadoApp de(BuildContext c) => c.dependOnInheritedWidgetOfExactType<Ambito>()!.notifier!;
}
