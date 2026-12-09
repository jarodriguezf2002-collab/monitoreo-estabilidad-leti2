import 'push_notifications.dart';
import 'dart:js_interop';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:excel/excel.dart' as xls;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:url_launcher/url_launcher.dart';
import 'package:web/web.dart' as web;

const String kSupabaseUrl = 'https://vzmnlkqdwuaiauznlijz.supabase.co';
const String kSupabaseKey = 'sb_publishable_JrzuRZu5E5J7aopUX8_5ow_lupeOMX9';

const String kColorPrimaryHex = '#003DA5';
const String kColorDangerHex = '#C8102E';
const String kColorSecondaryHex = '#666666';

Color hexToColor(String hex) {
  final clean = hex.replaceAll('#', '');
  final full = clean.length == 6 ? 'FF$clean' : clean;
  return Color(int.parse(full, radix: 16));
}

class MicrosoftSsoConfig {
  static const String clientId = '6e29c539-1074-4a31-a206-7fa7d7fdb9bf';
  static const String tenantId = '2f5a4c2b-1ce8-4b06-8a5c-7a77d7b80c9c';
  static String get redirectUri {
    final loc = web.window.location;
    if (loc.host.contains('github.io')) {
      final path = loc.pathname.endsWith('/') ? loc.pathname : '${loc.pathname}/';
      return '${loc.origin}$path';
    }
    return '${loc.origin}/';
  }
  static const List<String> scopes = [
    'openid',
    'profile',
    'email',
    'User.Read',
  ];
}

class UsuarioMicrosoft {
  final String nombre;
  final String correo;
  final String accessToken;

  const UsuarioMicrosoft({
    required this.nombre,
    required this.correo,
    required this.accessToken,
  });

  String get etiqueta => correo.isNotEmpty ? '$nombre ($correo)' : nombre;
}

class MicrosoftSsoService {
  static const String _keyVerifier = 'leti_pkce_verifier';
  static const String _keyState = 'leti_oauth_state';
  static const String _keyUser = 'leti_ms_user';

  static String _randomUrlSafeString(int length) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final rand = Random.secure();
    return List.generate(length, (_) => chars[rand.nextInt(chars.length)])
        .join();
  }

  static String _codeChallengeFromVerifier(String verifier) {
    final digest = sha256.convert(utf8.encode(verifier));
    return base64Url.encode(digest.bytes).replaceAll('=', '');
  }

  static UsuarioMicrosoft? cargarSesionGuardada() {
    final raw = web.window.sessionStorage.getItem(_keyUser);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return UsuarioMicrosoft(
        nombre: (map['nombre'] ?? 'Operador LETI').toString(),
        correo: (map['correo'] ?? '').toString(),
        accessToken: (map['accessToken'] ?? '').toString(),
      );
    } catch (_) {
      return null;
    }
  }

  static void guardarSesion(UsuarioMicrosoft user) {
    web.window.sessionStorage.setItem(
      _keyUser,
      jsonEncode({
        'nombre': user.nombre,
        'correo': user.correo,
        'accessToken': user.accessToken,
      }),
    );
  }

  static void cerrarSesion() {
    web.window.sessionStorage.removeItem(_keyUser);
    web.window.sessionStorage.removeItem(_keyVerifier);
    web.window.sessionStorage.removeItem(_keyState);
  }

  static Future<void> iniciarLogin() async {
    final verifier = _randomUrlSafeString(64);
    final challenge = _codeChallengeFromVerifier(verifier);
    final state = _randomUrlSafeString(24);

    web.window.sessionStorage.setItem(_keyVerifier, verifier);
    web.window.sessionStorage.setItem(_keyState, state);

    final authUri = Uri.https(
      'login.microsoftonline.com',
      '/${MicrosoftSsoConfig.tenantId}/oauth2/v2.0/authorize',
      {
        'client_id': MicrosoftSsoConfig.clientId,
        'response_type': 'code',
        'redirect_uri': MicrosoftSsoConfig.redirectUri,
        'response_mode': 'query',
        'scope': MicrosoftSsoConfig.scopes.join(' '),
        'state': state,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'prompt': 'select_account',
      },
    );

    await launchUrl(authUri, webOnlyWindowName: '_self');
  }

  static Future<UsuarioMicrosoft?> procesarRetornoSiExiste() async {
    final uri = Uri.base;
    final error = uri.queryParameters['error'];
    if (error != null && error.isNotEmpty) {
      final desc = uri.queryParameters['error_description'] ?? error;
      _limpiarQueryParamsUrl();
      throw Exception('Error de Microsoft SSO: $desc');
    }

    final code = uri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      return cargarSesionGuardada();
    }

    final returnedState = uri.queryParameters['state'];
    final savedState = web.window.sessionStorage.getItem(_keyState);
    final verifier = web.window.sessionStorage.getItem(_keyVerifier);

    _limpiarQueryParamsUrl();
    web.window.sessionStorage.removeItem(_keyState);
    web.window.sessionStorage.removeItem(_keyVerifier);

    if (savedState != null && returnedState != savedState) {
      throw Exception('Estado OAuth no coincide. Intenta iniciar sesión de nuevo.');
    }
    if (verifier == null || verifier.isEmpty) {
      throw Exception('No se encontró el verificador PKCE de la sesión.');
    }

    final tokenUrl = Uri.parse(
      'https://login.microsoftonline.com/${MicrosoftSsoConfig.tenantId}/oauth2/v2.0/token',
    );

    final tokenResp = await http.post(
      tokenUrl,
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'client_id': MicrosoftSsoConfig.clientId,
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': MicrosoftSsoConfig.redirectUri,
        'code_verifier': verifier,
        'scope': MicrosoftSsoConfig.scopes.join(' '),
      },
    );

    if (tokenResp.statusCode != 200) {
      throw Exception(
        'Error al obtener token de Microsoft (${tokenResp.statusCode}): ${tokenResp.body}',
      );
    }

    final tokenJson = jsonDecode(tokenResp.body) as Map<String, dynamic>;
    final accessToken = (tokenJson['access_token'] ?? '').toString();
    if (accessToken.isEmpty) {
      throw Exception('Microsoft no devolvió access_token.');
    }

    String nombre = 'Operador LETI';
    String correo = '';

    final graphResp = await http.get(
      Uri.parse('https://graph.microsoft.com/v1.0/me'),
      headers: {'Authorization': 'Bearer $accessToken'},
    );

    if (graphResp.statusCode == 200) {
      final me = jsonDecode(graphResp.body) as Map<String, dynamic>;
      nombre =
          (me['displayName'] ?? me['givenName'] ?? 'Operador LETI').toString();
      correo = (me['mail'] ?? me['userPrincipalName'] ?? '').toString();
    }

    final usuario = UsuarioMicrosoft(
      nombre: nombre,
      correo: correo,
      accessToken: accessToken,
    );
    guardarSesion(usuario);
    return usuario;
  }

  static void _limpiarQueryParamsUrl() {
    try {
      final cleanUrl = Uri.base.replace(queryParameters: {}).toString();
      web.window.history.replaceState(null, '', cleanUrl);
    } catch (_) {}
  }
}

class MedicionRegistro {
  final String fechaRaw;
  final String camara;
  final double temperatura;
  final double humedad;
  final String estado;

  const MedicionRegistro({
    required this.fechaRaw,
    required this.camara,
    required this.temperatura,
    required this.humedad,
    required this.estado,
  });

  bool get esAlerta {
    final norm = estado.trim().toLowerCase();
    return norm == 'alerta' || norm == 'alarma';
  }

  String get fechaLegible {
    final dt = fechaDateTime;
    if (dt != null) {
      final y = dt.year.toString().padLeft(4, '0');
      final m = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      final ss = dt.second.toString().padLeft(2, '0');
      return '$y-$m-$d $hh:$mm:$ss';
    }
    return fechaRaw.replaceFirst('T', ' ').split('.').first;
  }

  String get horaCorta {
    final dt = fechaDateTime;
    if (dt != null) {
      final d = dt.day.toString().padLeft(2, '0');
      final m = dt.month.toString().padLeft(2, '0');
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$d/$m $hh:$mm';
    }
    final parts = fechaLegible.split(' ');
    if (parts.length > 1 && parts[1].length >= 5) {
      return parts[1].substring(0, 5);
    }
    return fechaLegible;
  }

  String? get fechaIsoYYYYMMDD {
    final texto = fechaRaw.trim();
    final isoMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(texto);
    if (isoMatch != null) {
      return '${isoMatch.group(1)}-${isoMatch.group(2)}-${isoMatch.group(3)}';
    }
    final parsed = DateTime.tryParse(texto.replaceFirst(' ', 'T'));
    if (parsed == null) return null;
    final y = parsed.year.toString().padLeft(4, '0');
    final m = parsed.month.toString().padLeft(2, '0');
    final d = parsed.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  DateTime? get fechaDateTime =>
      DateTime.tryParse(fechaRaw.trim().replaceFirst(' ', 'T'));

  factory MedicionRegistro.fromJson(Map<String, dynamic> json) {
    final temp = double.tryParse('${json['temperatura'] ?? 0}') ?? 0.0;
    final hum = double.tryParse('${json['humedad'] ?? 0}') ?? 0.0;
    final estadoRaw = (json['estado'] ?? '').toString().trim();
    final estadoCalculado = estadoRaw.isNotEmpty
        ? estadoRaw
        : ((temp > 30 || hum > 80) ? 'Alerta' : 'Normal');

    return MedicionRegistro(
      fechaRaw: (json['fecha'] ?? '').toString(),
      camara: (json['camara'] ?? 'Cámara Natural').toString(),
      temperatura: temp,
      humedad: hum,
      estado: estadoCalculado,
    );
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initPushNotifications();
  runApp(const MonitoreoEstabilidadApp());
}

class MonitoreoEstabilidadApp extends StatelessWidget {
  const MonitoreoEstabilidadApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Monitoreo de Estabilidad - Grupo LETI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: hexToColor(kColorPrimaryHex),
      ),
      home: const DashboardEstabilidadPage(),
    );
  }
}

class DashboardEstabilidadPage extends StatefulWidget {
  const DashboardEstabilidadPage({super.key});

  @override
  State<DashboardEstabilidadPage> createState() =>
      _DashboardEstabilidadPageState();
}

class _DashboardEstabilidadPageState extends State<DashboardEstabilidadPage> {
  final Color primaryColor = hexToColor(kColorPrimaryHex);
  final Color dangerColor = hexToColor(kColorDangerHex);
  final Color secondaryColor = hexToColor(kColorSecondaryHex);

  UsuarioMicrosoft? _usuario;
  bool _verificandoSso = true;
  String? _errorSso;

  bool _darkMode = false;
  bool _cargandoDatos = false;
  String _ultimaActualizacion = '--';

  List<MedicionRegistro> _todosLosRegistros = [];
  String _filtroCamara = 'todas';
  String _filtroVista = 'todos';
  DateTime? _fechaInicio;
  DateTime? _fechaFin;

  int _paginaActual = 1;
  int _registrosPorPagina = 10;

  @override
  void initState() {
    super.initState();
    _inicializarSsoYCargar();
  }

  Future<void> _inicializarSsoYCargar() async {
    setState(() {
      _verificandoSso = true;
      _errorSso = null;
    });
    try {
      final user = await MicrosoftSsoService.procesarRetornoSiExiste();
      if (!mounted) return;
      setState(() {
        _usuario = user;
        _verificandoSso = false;
      });
      if (user != null) {
        await _cargarDatosSupabase();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorSso = e.toString().replaceFirst('Exception: ', '');
        _verificandoSso = false;
      });
    }
  }

  Future<void> _iniciarLoginMicrosoft() async {
    setState(() {
      _errorSso = null;
    });
    try {
      await MicrosoftSsoService.iniciarLogin();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorSso = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _cerrarSesion() {
    MicrosoftSsoService.cerrarSesion();
    setState(() {
      _usuario = null;
      _errorSso = null;
    });
  }

  Future<void> _cargarDatosSupabase() async {
    setState(() {
      _cargandoDatos = true;
    });
    try {
      final uri = Uri.parse(
        '$kSupabaseUrl/rest/v1/mediciones_dashboard?select=*&order=fecha.desc',
      );
      final resp = await http.get(
        uri,
        headers: {
          'apikey': kSupabaseKey,
          'Authorization': 'Bearer $kSupabaseKey',
        },
      );
      if (resp.statusCode != 200) {
        throw Exception('Error Supabase (${resp.statusCode})');
      }
      final list = jsonDecode(resp.body) as List<dynamic>;
      final parsed = list
          .map((e) => MedicionRegistro.fromJson(e as Map<String, dynamic>))
          .toList();

      parsed.sort((a, b) {
        final da = a.fechaDateTime?.millisecondsSinceEpoch ?? 0;
        final db = b.fechaDateTime?.millisecondsSinceEpoch ?? 0;
        return db.compareTo(da);
      });

      final now = DateTime.now();
      final horaFormateada =
          '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year} '
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

      if (!mounted) return;
      setState(() {
        _todosLosRegistros = parsed;
        _ultimaActualizacion = horaFormateada;
        _paginaActual = 1;
      });
    } catch (e) {
      if (!mounted) return;
      _mostrarAviso('No se pudieron cargar los datos: $e', esError: true);
    } finally {
      if (mounted) {
        setState(() {
          _cargandoDatos = false;
        });
      }
    }
  }

  void _mostrarAviso(String mensaje, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: esError ? dangerColor : primaryColor,
      ),
    );
  }

  String _formatDateInput(DateTime? d) {
    if (d == null) return '';
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  String _timestampArchivo() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    return '$y$m${d}_$hh$mm';
  }

  String _fechaHoraActualIso() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm:$ss';
  }

  Future<void> _seleccionarFecha({required bool esInicio}) async {
    final inicial = esInicio
        ? (_fechaInicio ?? DateTime.now())
        : (_fechaFin ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: DateTime(2023, 1, 1),
      lastDate: DateTime(2030, 12, 31),
    );
    if (picked == null) return;
    setState(() {
      if (esInicio) {
        _fechaInicio = picked;
      } else {
        _fechaFin = picked;
      }
      _paginaActual = 1;
    });
  }

  void _limpiarFiltros() {
    setState(() {
      _filtroCamara = 'todas';
      _filtroVista = 'todos';
      _fechaInicio = null;
      _fechaFin = null;
      _paginaActual = 1;
    });
  }

  List<MedicionRegistro> get _registrosFiltrados {
    final iniStr = _formatDateInput(_fechaInicio);
    final finStr = _formatDateInput(_fechaFin);

    return _todosLosRegistros.where((r) {
      if (_filtroCamara != 'todas' && r.camara != _filtroCamara) return false;
      if (_filtroVista == 'alarmas' && !r.esAlerta) return false;

      final fIso = r.fechaIsoYYYYMMDD;
      if (iniStr.isNotEmpty && (fIso == null || fIso.compareTo(iniStr) < 0)) {
        return false;
      }
      if (finStr.isNotEmpty && (fIso == null || fIso.compareTo(finStr) > 0)) {
        return false;
      }
      return true;
    }).toList();
  }

  MedicionRegistro? _ultimaLecturaCamara(String nombreCamara) {
    for (final r in _todosLosRegistros) {
      if (r.camara == nombreCamara) return r;
    }
    return null;
  }

  Map<String, double?> _calcularMinMax(
    List<MedicionRegistro> registros,
    String nombreCamara,
  ) {
    final items = registros.where((r) => r.camara == nombreCamara).toList();
    if (items.isEmpty) {
      return {'tMin': null, 'tMax': null, 'hMin': null, 'hMax': null};
    }
    double tMin = items.first.temperatura;
    double tMax = items.first.temperatura;
    double hMin = items.first.humedad;
    double hMax = items.first.humedad;

    for (final item in items) {
      if (item.temperatura < tMin) tMin = item.temperatura;
      if (item.temperatura > tMax) tMax = item.temperatura;
      if (item.humedad < hMin) hMin = item.humedad;
      if (item.humedad > hMax) hMax = item.humedad;
    }
    return {'tMin': tMin, 'tMax': tMax, 'hMin': hMin, 'hMax': hMax};
  }

  void _descargarBytesEnNavegador(
    Uint8List bytes,
    String nombreArchivo,
    String mimeType,
  ) {
    final jsArray = bytes.toJS;
    final blob = web.Blob(
      [jsArray].toJS,
      web.BlobPropertyBag(type: mimeType),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
    anchor.href = url;
    anchor.download = nombreArchivo;
    web.document.body?.appendChild(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
  }

  void _exportarExcel() {
    final datos = _registrosFiltrados;
    final excelDoc = xls.Excel.createExcel();
    const nombreHoja = 'Monitoreo_Estabilidad';
    final sheet = excelDoc[nombreHoja];
    if (excelDoc.sheets.containsKey('Sheet1')) {
      excelDoc.delete('Sheet1');
    }

    final mmNatural = _calcularMinMax(datos, 'Cámara Natural');
    final mmAcelerada = _calcularMinMax(datos, 'Cámara Acelerada');
    final rangoFechas =
        '${_fechaInicio != null ? _formatDateInput(_fechaInicio) : 'Inicio'} a ${_fechaFin != null ? _formatDateInput(_fechaFin) : 'Actual'}';
    final filtroVistaLabel =
        _filtroVista == 'alarmas' ? 'Solo Alarmas' : 'Todos los Eventos';
    final usuarioTexto = _usuario?.etiqueta ?? 'Operador LETI (SSO)';

    sheet.appendRow([
      xls.TextCellValue('REPORTE DE MONITOREO DE ESTABILIDAD - GRUPO LETI'),
    ]);
    sheet.appendRow([
      xls.TextCellValue('Generado:'),
      xls.TextCellValue(_fechaHoraActualIso()),
      xls.TextCellValue('Usuario:'),
      xls.TextCellValue(usuarioTexto),
    ]);
    sheet.appendRow([
      xls.TextCellValue('Filtro Cámara:'),
      xls.TextCellValue(_filtroCamara),
      xls.TextCellValue('Filtro Eventos:'),
      xls.TextCellValue(filtroVistaLabel),
    ]);
    sheet.appendRow([
      xls.TextCellValue('Rango Fechas:'),
      xls.TextCellValue(rangoFechas),
      xls.TextCellValue('Total Registros:'),
      xls.IntCellValue(datos.length),
    ]);
    sheet.appendRow([xls.TextCellValue('')]);
    sheet.appendRow([
      xls.TextCellValue('RESUMEN ESTADÍSTICO'),
      xls.TextCellValue('Temp Mín (°C)'),
      xls.TextCellValue('Temp Máx (°C)'),
      xls.TextCellValue('Hum Mín (%)'),
      xls.TextCellValue('Hum Máx (%)'),
    ]);
    sheet.appendRow([
      xls.TextCellValue('Cámara Natural'),
      mmNatural['tMin'] != null
          ? xls.DoubleCellValue(mmNatural['tMin']!)
          : xls.TextCellValue('--'),
      mmNatural['tMax'] != null
          ? xls.DoubleCellValue(mmNatural['tMax']!)
          : xls.TextCellValue('--'),
      mmNatural['hMin'] != null
          ? xls.DoubleCellValue(mmNatural['hMin']!)
          : xls.TextCellValue('--'),
      mmNatural['hMax'] != null
          ? xls.DoubleCellValue(mmNatural['hMax']!)
          : xls.TextCellValue('--'),
    ]);
    sheet.appendRow([
      xls.TextCellValue('Cámara Acelerada'),
      mmAcelerada['tMin'] != null
          ? xls.DoubleCellValue(mmAcelerada['tMin']!)
          : xls.TextCellValue('--'),
      mmAcelerada['tMax'] != null
          ? xls.DoubleCellValue(mmAcelerada['tMax']!)
          : xls.TextCellValue('--'),
      mmAcelerada['hMin'] != null
          ? xls.DoubleCellValue(mmAcelerada['hMin']!)
          : xls.TextCellValue('--'),
      mmAcelerada['hMax'] != null
          ? xls.DoubleCellValue(mmAcelerada['hMax']!)
          : xls.TextCellValue('--'),
    ]);
    sheet.appendRow([xls.TextCellValue('')]);
    sheet.appendRow([
      xls.TextCellValue('Fecha y Hora'),
      xls.TextCellValue('Cámara'),
      xls.TextCellValue('Temperatura (°C)'),
      xls.TextCellValue('Humedad (%)'),
      xls.TextCellValue('Estado'),
    ]);

    for (final r in datos) {
      sheet.appendRow([
        xls.TextCellValue(r.fechaLegible),
        xls.TextCellValue(r.camara),
        xls.DoubleCellValue(r.temperatura),
        xls.DoubleCellValue(r.humedad),
        xls.TextCellValue(r.estado),
      ]);
    }

    final boldStyle = xls.CellStyle(bold: true);
    for (final col in ['A', 'B', 'C', 'D', 'E']) {
      sheet.cell(xls.CellIndex.indexByString('${col}1')).cellStyle = boldStyle;
      sheet.cell(xls.CellIndex.indexByString('${col}6')).cellStyle = boldStyle;
      sheet.cell(xls.CellIndex.indexByString('${col}10')).cellStyle = boldStyle;
    }
    final azulSuave = xls.ExcelColor.fromHexString('#FFEBF4FA');
    final verdeSuave = xls.ExcelColor.fromHexString('#FFECF7F0');
    const filaInicioDatos = 11;

    for (var i = 0; i < datos.length; i++) {
      final colorFila = i.isEven ? azulSuave : verdeSuave;
      final estiloFila = xls.CellStyle(backgroundColorHex: colorFila);
      final filaNum = filaInicioDatos + i;
      for (final col in ['A', 'B', 'C', 'D', 'E']) {
        sheet.cell(xls.CellIndex.indexByString('$col$filaNum')).cellStyle = estiloFila;
      }
    }

    final encoded = excelDoc.encode();
    if (encoded == null) {
      _mostrarAviso('No se pudo generar el archivo Excel.', esError: true);
      return;
    }
    final sufijo = _filtroVista == 'alarmas' ? '_Alarmas' : '';
    final fileName =
        'Reporte_Estabilidad_LETI$sufijo\_${_timestampArchivo()}.xlsx';
    _descargarBytesEnNavegador(
      Uint8List.fromList(encoded),
      fileName,
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    _mostrarAviso('Excel descargado: $fileName (${datos.length} registros)');
  }

  pw.Widget _buildGraficaVectorialPdf({
    required String titulo,
    required String unidad,
    required List<MedicionRegistro> serie,
    required bool esTemperatura,
    required PdfColor colorLinea,
  }) {
    final _esAcel726 = titulo.toLowerCase().contains('acelerada');
        final pdfPrimary = PdfColor.fromHex(_esAcel726 ? kColorDangerHex : kColorPrimaryHex);
        final pdfDanger = PdfColor.fromHex(_esAcel726 ? kColorPrimaryHex : kColorDangerHex);
    final pdfBorder = PdfColor.fromHex('#CCCCCC');
    final pdfGrid = PdfColor.fromHex('#EAEAEA');
    final pdfTextMuted = PdfColor.fromHex('#555555');

    final valores = serie
        .map((r) => esTemperatura ? r.temperatura : r.humedad)
        .toList();

    double minVal = valores.isEmpty ? 0.0 : valores.first;
    double maxVal = valores.isEmpty ? 10.0 : valores.first;
    for (final v in valores) {
      if (v < minVal) minVal = v;
      if (v > maxVal) maxVal = v;
    }
    if ((maxVal - minVal).abs() < 0.01) {
      minVal -= 1.0;
      maxVal += 1.0;
    } else {
      final pad = (maxVal - minVal) * 0.1;
      minVal -= pad;
      maxVal += pad;
    }
    final rango = maxVal - minVal;

    const double chartW = 515.0;
    const double chartH = 115.0;
    const double leftPad = 36.0;
    const double rightPad = 12.0;
    const double topPad = 8.0;
    const double bottomPad = 20.0;
    const double plotW = chartW - leftPad - rightPad;
    const double plotH = chartH - topPad - bottomPad;

    final yLabels = <pw.Widget>[];
    for (int t = 0; t <= 4; t++) {
      final frac = t / 4.0;
      final val = minVal + frac * rango;
      final yTop = (topPad + (1.0 - frac) * plotH) - 4;
      yLabels.add(
        pw.Positioned(
          left: 0,
          top: yTop,
          child: pw.SizedBox(
            width: leftPad - 4,
            child: pw.Text(
              val.toStringAsFixed(1),
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(fontSize: 6.5, color: pdfTextMuted),
            ),
          ),
        ),
      );
    }

    final xLabels = <pw.Widget>[];
    if (serie.isNotEmpty) {
      final xCount = min(5, serie.length);
      for (int k = 0; k < xCount; k++) {
        final idx = xCount == 1
            ? 0
            : ((k / (xCount - 1)) * (serie.length - 1)).round();
        final xPos = serie.length == 1
            ? leftPad + plotW / 2
            : leftPad + (idx / (serie.length - 1)) * plotW;
        xLabels.add(
          pw.Positioned(
            left: (xPos - 22).clamp(0.0, chartW - 46),
            top: chartH - bottomPad + 4,
            child: pw.SizedBox(
              width: 46,
              child: pw.Text(
                serie[idx].horaCorta,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 6.5, color: pdfTextMuted),
              ),
            ),
          ),
        );
      }
    }

    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 8),
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: pdfBorder, width: 0.7),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                titulo,
                style: pw.TextStyle(
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                  color: pdfPrimary,
                ),
              ),
              pw.Text(
                serie.isEmpty
                    ? 'Sin datos'
                    : 'Mín: ${valores.reduce(min).toStringAsFixed(1)} $unidad  |  Máx: ${valores.reduce(max).toStringAsFixed(1)} $unidad',
                style: pw.TextStyle(fontSize: 7, color: pdfTextMuted),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.SizedBox(
            width: chartW,
            height: chartH,
            child: pw.Stack(
              children: [
                pw.CustomPaint(
                  size: const PdfPoint(chartW, chartH),
                  painter: (PdfGraphics canvas, PdfPoint size) {
                    final pLeft = leftPad;
                    final pRight = size.x - rightPad;
                    final pBottom = bottomPad;
                    final pTop = size.y - topPad;
                    final w = pRight - pLeft;
                    final h = pTop - pBottom;

                    // Cuadrícula horizontal
                    canvas
                      ..setStrokeColor(pdfGrid)
                      ..setLineWidth(0.5);
                    for (int t = 1; t <= 4; t++) {
                      final y = pBottom + (t / 4.0) * h;
                      canvas
                        ..moveTo(pLeft, y)
                        ..lineTo(pRight, y)
                        ..strokePath();
                    }

                    // Ejes X y Y
                    canvas
                      ..setStrokeColor(PdfColors.grey600)
                      ..setLineWidth(0.8)
                      ..moveTo(pLeft, pTop)
                      ..lineTo(pLeft, pBottom)
                      ..lineTo(pRight, pBottom)
                      ..strokePath();

                    if (valores.isEmpty || w <= 0 || h <= 0) return;

                    final pts = <PdfPoint>[];
                    for (int i = 0; i < valores.length; i++) {
                      final x = valores.length == 1
                          ? pLeft + w / 2
                          : pLeft + (i / (valores.length - 1)) * w;
                      final norm = (valores[i] - minVal) / rango;
                      final y = pBottom + norm * h;
                      pts.add(PdfPoint(x, y));
                    }

                    if (pts.length >= 2) {
                      canvas
                        ..setStrokeColor(colorLinea)
                        ..setLineWidth(1.4)
                        ..moveTo(pts.first.x, pts.first.y);
                      for (int i = 1; i < pts.length; i++) {
                        canvas.lineTo(pts[i].x, pts[i].y);
                      }
                      canvas.strokePath();
                    }

                    for (int i = 0; i < pts.length; i++) {
                      final isAlert = serie[i].esAlerta;
                      final _colorAlertaPdf = PdfColor.fromHex(titulo.toLowerCase().contains('acelerada') ? kColorPrimaryHex : kColorDangerHex);
                      canvas
                        ..setFillColor(isAlert ? _colorAlertaPdf : colorLinea)
                        ..drawEllipse(
                          pts[i].x,
                          pts[i].y,
                          pts.length > 70 ? 1.4 : 2.0,
                          pts.length > 70 ? 1.4 : 2.0,
                        )
                        ..fillPath();
                    }
                  },
                ),
                ...yLabels,
                ...xLabels,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _exportarPdf() async {
    final datos = _registrosFiltrados;
    final doc = pw.Document();
        final _esAcelPdf = _filtroCamara == 'Cámara Acelerada' || _filtroCamara == 'todas';
        final pdfPrimary = PdfColor.fromHex(_esAcelPdf ? kColorDangerHex : kColorPrimaryHex);
        final pdfDanger = PdfColor.fromHex(_esAcelPdf ? kColorPrimaryHex : kColorDangerHex);
    final pdfBoxBg = PdfColor.fromHex('#F4F6F9');
    final pdfAlertRowBg = PdfColor.fromHex('#FDECEA');
    final pdfNormalText = PdfColor.fromHex('#1E7E34');

    final usuarioLabel = _usuario?.etiqueta ?? 'Operador LETI (SSO)';
    final mmNatural = _calcularMinMax(datos, 'Cámara Natural');
    final mmAcelerada = _calcularMinMax(datos, 'Cámara Acelerada');
    final rangoFechas =
        '${_fechaInicio != null ? _formatDateInput(_fechaInicio) : 'Inicio'} a ${_fechaFin != null ? _formatDateInput(_fechaFin) : 'Actual'}';
    final filtroVistaLabel =
        _filtroVista == 'alarmas' ? 'Solo Alarmas' : 'Todos los Eventos';

                final camarasParaGrafica = <String>[];
                if (_filtroCamara == 'todas' || _filtroCamara == 'Cámara Natural') {
      camarasParaGrafica.add('Cámara Natural');
    }
    if (_filtroCamara == 'todas' || _filtroCamara == 'Cámara Acelerada') {
      camarasParaGrafica.add('Cámara Acelerada');
    }

    final graficasWidgets = <pw.Widget>[];
    for (final cam in camarasParaGrafica) {
                  final _esCamAcelLoop = cam.toLowerCase().contains('acelerada');
                  final _colorSerieCam = PdfColor.fromHex(_esCamAcelLoop ? kColorDangerHex : kColorPrimaryHex);
                  final _colorAlertaCam = PdfColor.fromHex(_esCamAcelLoop ? kColorPrimaryHex : kColorDangerHex);
      final serieCam = datos
          .where((r) => r.camara == cam)
          .toList()
          .reversed
          .toList();
      final colorCam =
          cam == 'Cámara Natural' ? pdfPrimary : pdfDanger;

      graficasWidgets.add(
        _buildGraficaVectorialPdf(
          titulo: 'Tendencia de Temperatura - $cam (${serieCam.length} puntos)',
          unidad: '°C',
          serie: serieCam,
          esTemperatura: true,
          colorLinea: _colorSerieCam,
        ),
      );
      graficasWidgets.add(
        _buildGraficaVectorialPdf(
          titulo: 'Tendencia de Humedad - $cam (${serieCam.length} puntos)',
          unidad: '%',
          serie: serieCam,
          esTemperatura: false,
          colorLinea: _colorSerieCam,
        ),
      );
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(26, 24, 26, 24),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'MONITOREO DE ESTABILIDAD - GRUPO LETI',
                      style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                        color: pdfPrimary,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Control de Temperatura y Humedad Relativa',
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        color: PdfColor.fromHex(kColorSecondaryHex),
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  'Pág. ${context.pageNumber} / ${context.pagesCount}',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColor.fromHex(kColorSecondaryHex),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 5),
            pw.Container(height: 1.8, color: pdfPrimary),
            pw.SizedBox(height: 10),
          ],
        ),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 6),
          child: pw.Text(
            'Laboratorios Leti, S.A.V. - Reporte Oficial de Estabilidad   |   Pág. ${context.pageNumber} / ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
          ),
        ),
        build: (context) => [
          // Recuadro Parámetros del Reporte
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: pdfBoxBg,
              borderRadius: pw.BorderRadius.circular(5),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Parámetros del Reporte',
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                    color: pdfPrimary,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Fecha de emisión: ${_fechaHoraActualIso()}   |   Usuario: $usuarioLabel',
                  style: const pw.TextStyle(fontSize: 8.5),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Cámara: $_filtroCamara   |   Vista: $filtroVistaLabel   |   Período: $rangoFechas   |   Registros: ${datos.length}',
                  style: const pw.TextStyle(fontSize: 8.5),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),

          // Tabla Resumen Estadístico
          pw.TableHelper.fromTextArray(
            headers: [
              'Cámara',
              'Temp Mín',
              'Temp Máx',
              'Hum Mín',
              'Hum Máx',
            ],
            data: [
              [
                'Cámara Natural',
                mmNatural['tMin'] != null
                    ? '${mmNatural['tMin']!.toStringAsFixed(1)} °C'
                    : '--',
                mmNatural['tMax'] != null
                    ? '${mmNatural['tMax']!.toStringAsFixed(1)} °C'
                    : '--',
                mmNatural['hMin'] != null
                    ? '${mmNatural['hMin']!.toStringAsFixed(1)} %'
                    : '--',
                mmNatural['hMax'] != null
                    ? '${mmNatural['hMax']!.toStringAsFixed(1)} %'
                    : '--',
              ],
              [
                'Cámara Acelerada',
                mmAcelerada['tMin'] != null
                    ? '${mmAcelerada['tMin']!.toStringAsFixed(1)} °C'
                    : '--',
                mmAcelerada['tMax'] != null
                    ? '${mmAcelerada['tMax']!.toStringAsFixed(1)} °C'
                    : '--',
                mmAcelerada['hMin'] != null
                    ? '${mmAcelerada['hMin']!.toStringAsFixed(1)} %'
                    : '--',
                mmAcelerada['hMax'] != null
                    ? '${mmAcelerada['hMax']!.toStringAsFixed(1)} %'
                    : '--',
              ],
            ],
            headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
              fontSize: 8.5,
            ),
            headerDecoration: pw.BoxDecoration(color: pdfPrimary),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 5,
            ),
            border: pw.TableBorder.all(color: PdfColors.black, width: 0.7),
          ),
          pw.SizedBox(height: 14),

          // Sección Gráficas de Tendencia
          pw.Text(
            'Gráficas de Tendencia (Período Filtrado)',
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: pdfPrimary,
            ),
          ),
          pw.SizedBox(height: 6),
          ...graficasWidgets,
          pw.SizedBox(height: 10),

          // Sección Detalle de Mediciones Registradas
          pw.Text(
            'Detalle de Mediciones Registradas',
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: pdfPrimary,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(
              color: PdfColor.fromHex('#DDDDDD'),
              width: 0.5,
            ),
            columnWidths: const {
              0: pw.FlexColumnWidth(2.2),
              1: pw.FlexColumnWidth(2.0),
              2: pw.FlexColumnWidth(1.3),
              3: pw.FlexColumnWidth(1.2),
              4: pw.FlexColumnWidth(1.1),
            },
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: pdfPrimary),
                children: [
                  'Fecha y Hora',
                  'Cámara',
                  'Temperatura',
                  'Humedad',
                  'Estado',
                ]
                    .map(
                      (h) => pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 5,
                        ),
                        child: pw.Text(
                          h,
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 8.5,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              if (datos.isEmpty)
                pw.TableRow(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Text(
                        'Sin registros para el filtro actual',
                        style: const pw.TextStyle(fontSize: 8),
                      ),
                    ),
                    pw.SizedBox(),
                    pw.SizedBox(),
                    pw.SizedBox(),
                    pw.SizedBox(),
                  ],
                )
              else
                ...datos.map((r) {
                  final esAlerta = r.esAlerta;
                  return pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: esAlerta ? pdfAlertRowBg : PdfColors.white,
                    ),
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: pw.Text(
                          r.fechaLegible,
                          style: const pw.TextStyle(fontSize: 8),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: pw.Text(
                          r.camara,
                          style: const pw.TextStyle(fontSize: 8),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: pw.Text(
                          '${r.temperatura.toStringAsFixed(1)} °C',
                          style: const pw.TextStyle(fontSize: 8),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: pw.Text(
                          '${r.humedad.toStringAsFixed(0)} %',
                          style: const pw.TextStyle(fontSize: 8),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: pw.Text(
                          r.estado,
                          style: pw.TextStyle(
                            fontSize: 8,
                            fontWeight: pw.FontWeight.bold,
                            color: esAlerta ? pdfDanger : pdfNormalText,
                          ),
                        ),
                      ),
                    ],
                  );
                }),
            ],
          ),
        ],
      ),
    );

    final bytes = await doc.save();
    final sufijo = _filtroVista == 'alarmas' ? '_Alarmas' : '';
    final fileName =
        'Reporte_Estabilidad_LETI$sufijo\_${_timestampArchivo()}.pdf';
    _descargarBytesEnNavegador(bytes, fileName, 'application/pdf');
    _mostrarAviso('PDF descargado: $fileName (${datos.length} registros)');
  }

  @override
  Widget build(BuildContext context) {
    final bgColor =
        _darkMode ? const Color(0xFF121212) : const Color(0xFFEDEDED);
    final cardColor =
        _darkMode ? const Color(0xFF1E1E1E) : const Color(0xFFFFFFFF);
    final textMain =
        _darkMode ? const Color(0xFFFFFFFF) : const Color(0xFF333333);

    if (_verificandoSso) {
      return Scaffold(
        backgroundColor: bgColor,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: primaryColor),
              const SizedBox(height: 14),
              Text(
                'Verificando sesión corporativa Microsoft SSO...',
                style: TextStyle(color: textMain),
              ),
            ],
          ),
        ),
      );
    }

    if (_usuario == null) {
      return Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [primaryColor, secondaryColor],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Center(
            child: Card(
              elevation: 8,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: Container(
                width: 420,
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'MONITOREO DE ESTABILIDAD',
                      style: TextStyle(
                        color: primaryColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Laboratorios LETI, S.A.V.',
                      style: TextStyle(color: secondaryColor, fontSize: 14),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Inicia sesión con tu cuenta corporativa de Microsoft para acceder al panel de cámaras.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _iniciarLoginMicrosoft,
                        icon: const Icon(Icons.login),
                        label: const Text('INICIAR SESIÓN CON MICROSOFT'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    if (_errorSso != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _errorSso!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: dangerColor, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final filtrados = _registrosFiltrados;
    final totalPaginas = max(1, (filtrados.length / _registrosPorPagina).ceil());
    final paginaSegura = min(_paginaActual, totalPaginas);
    final inicioIdx = (paginaSegura - 1) * _registrosPorPagina;
    final finIdx = min(inicioIdx + _registrosPorPagina, filtrados.length);
    final paginaItems = filtrados.sublist(inicioIdx, finIdx);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'MONITOREO DE ESTABILIDAD',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            Text(
              'Control de Temperatura y Humedad Relativa - Grupo LETI',
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: Text(
                _usuario!.nombre,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Cambiar tema claro/oscuro',
            onPressed: () => setState(() => _darkMode = !_darkMode),
            icon: Icon(_darkMode ? Icons.light_mode : Icons.dark_mode),
          ),
          IconButton(
            tooltip: 'Actualizar datos',
            onPressed: _cargandoDatos ? null : _cargarDatosSupabase,
            icon: const Icon(Icons.refresh),
          ),
          TextButton.icon(
            onPressed: _cerrarSesion,
            icon: const Icon(Icons.logout, color: Colors.white, size: 18),
            label: const Text('Salir', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildBarraFiltros(cardColor, textMain),
                const SizedBox(height: 16),
                _buildTarjetasCamaras(cardColor, textMain, filtrados),
                const SizedBox(height: 16),
                _buildGraficas(cardColor, textMain, filtrados),
                const SizedBox(height: 16),
                _buildTablaEventos(
                  cardColor,
                  textMain,
                  filtrados.length,
                  paginaSegura,
                  totalPaginas,
                  paginaItems,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBarraFiltros(Color cardColor, Color textMain) {
    return Card(
      color: cardColor,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Última actualización: $_ultimaActualizacion',
              style: TextStyle(fontSize: 12.5, color: textMain),
            ),
            DropdownButton<String>(
              value: _filtroCamara,
              items: const [
                DropdownMenuItem(value: 'todas', child: Text('Todas las Cámaras')),
                DropdownMenuItem(
                  value: 'Cámara Natural',
                  child: Text('Cámara Natural'),
                ),
                DropdownMenuItem(
                  value: 'Cámara Acelerada',
                  child: Text('Cámara Acelerada'),
                ),
              ],
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    _filtroCamara = v;
                    _paginaActual = 1;
                  });
                }
              },
            ),
            OutlinedButton.icon(
              onPressed: () => _seleccionarFecha(esInicio: true),
              icon: const Icon(Icons.calendar_today, size: 15),
              label: Text(
                _fechaInicio == null
                    ? 'Desde'
                    : 'Desde: ${_formatDateInput(_fechaInicio)}',
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => _seleccionarFecha(esInicio: false),
              icon: const Icon(Icons.event, size: 15),
              label: Text(
                _fechaFin == null
                    ? 'Hasta'
                    : 'Hasta: ${_formatDateInput(_fechaFin)}',
              ),
            ),
            DropdownButton<String>(
              value: _filtroVista,
              items: const [
                DropdownMenuItem(value: 'todos', child: Text('Todos los Eventos')),
                DropdownMenuItem(value: 'alarmas', child: Text('Solo Alarmas')),
              ],
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    _filtroVista = v;
                    _paginaActual = 1;
                  });
                }
              },
            ),
            TextButton(
              onPressed: _limpiarFiltros,
              child: const Text('Limpiar filtros'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTarjetasCamaras(
    Color cardColor,
    Color textMain,
    List<MedicionRegistro> filtrados,
  ) {
    final camaras = <String>[];
    if (_filtroCamara == 'todas' || _filtroCamara == 'Cámara Natural') {
      camaras.add('Cámara Natural');
    }
    if (_filtroCamara == 'todas' || _filtroCamara == 'Cámara Acelerada') {
      camaras.add('Cámara Acelerada');
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final dosColumnas = constraints.maxWidth >= 700 && camaras.length > 1;
        final children = camaras.map((cam) {
          final actual = _ultimaLecturaCamara(cam);
          final mm = _calcularMinMax(filtrados, cam);
          final esAlerta = actual?.esAlerta ?? false;

          return Card(
            color: cardColor,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cam,
                    style: TextStyle(
                      color: primaryColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const Divider(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Column(
                        children: [
                          Text(
                            'TEMPERATURA ACTUAL',
                            style: TextStyle(fontSize: 11, color: secondaryColor),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            actual != null ? '${actual.temperatura} °C' : '-- °C',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: textMain,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        children: [
                          Text(
                            'HUMEDAD ACTUAL',
                            style: TextStyle(fontSize: 11, color: secondaryColor),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            actual != null ? '${actual.humedad} %' : '-- %',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: textMain,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      border: Border(left: BorderSide(color: primaryColor, width: 4)),
                      color: _darkMode
                          ? Colors.white.withValues(alpha: 0.04)
                          : const Color(0xFFF5F7FA),
                    ),
                    child: Text(
                      'Filtrado -> Temp: ${mm['tMin'] ?? '--'} / ${mm['tMax'] ?? '--'} °C  |  '
                      'Hum: ${mm['hMin'] ?? '--'} / ${mm['hMax'] ?? '--'} %',
                      style: TextStyle(fontSize: 12.5, color: textMain),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      color: esAlerta
                          ? dangerColor.withValues(alpha: 0.15)
                          : const Color(0xFFD4EDDA),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      (actual?.estado ?? 'NORMAL').toUpperCase(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: esAlerta ? dangerColor : const Color(0xFF155724),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList();

        if (dosColumnas) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: children[0]),
              const SizedBox(width: 16),
              Expanded(child: children[1]),
            ],
          );
        }
        return Column(
          children: children
              .map((w) => Padding(padding: const EdgeInsets.only(bottom: 12), child: w))
              .toList(),
        );
      },
    );
  }

  Widget _buildGraficas(
    Color cardColor,
    Color textMain,
    List<MedicionRegistro> filtrados,
  ) {
    final camaras = <String>[];
    if (_filtroCamara == 'todas' || _filtroCamara == 'Cámara Natural') {
      camaras.add('Cámara Natural');
    }
    if (_filtroCamara == 'todas' || _filtroCamara == 'Cámara Acelerada') {
      camaras.add('Cámara Acelerada');
    }

    return Column(
      children: camaras.map((cam) {
        final serie = filtrados
            .where((r) => r.camara == cam)
            .toList()
            .reversed
            .toList();
        final colorLinea = cam.toLowerCase().contains('acelerada') ? dangerColor : primaryColor;

        return Card(
          color: cardColor,
          margin: const EdgeInsets.only(bottom: 14),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tendencia - $cam (${serie.length} puntos)',
                  style: TextStyle(
                    color: primaryColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 12),
                _GraficaInteractivaSerie(
                  titulo: 'Temperatura (°C)',
                  unidad: '°C',
                  registros: serie,
                  esTemperatura: true,
                  colorLinea: colorLinea,
                  darkMode: _darkMode,
                  textMain: textMain,
                ),
                const SizedBox(height: 18),
                _GraficaInteractivaSerie(
                  titulo: 'Humedad (%)',
                  unidad: '%',
                  registros: serie,
                  esTemperatura: false,
                  colorLinea: cam.toLowerCase().contains('acelerada') ? dangerColor : primaryColor,
                  darkMode: _darkMode,
                  textMain: textMain,
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTablaEventos(
    Color cardColor,
    Color textMain,
    int totalFiltrados,
    int paginaSegura,
    int totalPaginas,
    List<MedicionRegistro> paginaItems,
  ) {
    final tituloTabla = _filtroVista == 'alarmas'
        ? 'Historial Exclusivo de Alarmas (Filtrado)'
        : 'Historial de Todos los Eventos (Filtrado)';

    return Card(
      color: cardColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tituloTabla,
              style: TextStyle(
                color: primaryColor,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: _exportarExcel,
                  icon: const Icon(Icons.table_chart, size: 18),
                  label: const Text('Exportar Excel'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF28A745),
                    foregroundColor: Colors.white,
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: _exportarPdf,
                  icon: const Icon(Icons.picture_as_pdf, size: 18),
                  label: const Text('Exportar PDF'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: dangerColor,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: [
                  DataColumn(
                    label: Text('Fecha y Hora', style: TextStyle(color: textMain)),
                  ),
                  DataColumn(
                    label: Text('Cámara', style: TextStyle(color: textMain)),
                  ),
                  DataColumn(
                    label: Text('Temperatura', style: TextStyle(color: textMain)),
                  ),
                  DataColumn(
                    label: Text('Humedad', style: TextStyle(color: textMain)),
                  ),
                  DataColumn(
                    label: Text('Estado', style: TextStyle(color: textMain)),
                  ),
                ],
                rows: paginaItems.isEmpty
                    ? [
                        DataRow(
                          cells: [
                            DataCell(
                              Text(
                                'Sin registros para el filtro seleccionado',
                                style: TextStyle(color: secondaryColor),
                              ),
                            ),
                            const DataCell(Text('')),
                            const DataCell(Text('')),
                            const DataCell(Text('')),
                            const DataCell(Text('')),
                          ],
                        ),
                      ]
                    : paginaItems
                        .map(
                          (item) => DataRow(
                            cells: [
                              DataCell(
                                Text(item.fechaLegible, style: TextStyle(color: textMain)),
                              ),
                              DataCell(
                                Text(
                                  item.camara,
                                  style: TextStyle(
                                    color: textMain,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '${item.temperatura} °C',
                                  style: TextStyle(color: textMain),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '${item.humedad} %',
                                  style: TextStyle(color: textMain),
                                ),
                              ),
                              DataCell(
                                Text(
                                  item.estado,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: item.esAlerta
                                        ? dangerColor
                                        : const Color(0xFF28A745),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                        .toList(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Página $paginaSegura de $totalPaginas (Total: $totalFiltrados)',
                  style: TextStyle(fontSize: 12.5, color: secondaryColor),
                ),
                Row(
                  children: [
                    IconButton(
                      onPressed: paginaSegura > 1
                          ? () => setState(() => _paginaActual = paginaSegura - 1)
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    IconButton(
                      onPressed: paginaSegura < totalPaginas
                          ? () => setState(() => _paginaActual = paginaSegura + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                    DropdownButton<int>(
                      value: _registrosPorPagina,
                      items: const [10, 25, 50, 100]
                          .map(
                            (n) => DropdownMenuItem<int>(
                              value: n,
                              child: Text('$n / pág'),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _registrosPorPagina = val;
                            _paginaActual = 1;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GraficaInteractivaSerie extends StatefulWidget {
  final String titulo;
  final String unidad;
  final List<MedicionRegistro> registros;
  final bool esTemperatura;
  final Color colorLinea;
      final bool esCamaraAcelerada;
  
      final bool darkMode;
  final Color textMain;

  const _GraficaInteractivaSerie({
    required this.titulo,
    required this.unidad,
    required this.registros,
    required this.esTemperatura,
    required this.colorLinea,
        this.esCamaraAcelerada = false,
    required this.darkMode,
    required this.textMain,
  });

  @override
  State<_GraficaInteractivaSerie> createState() =>
      _GraficaInteractivaSerieState();
}

class _GraficaInteractivaSerieState extends State<_GraficaInteractivaSerie> {
  int? _indiceHover;

  static const double _leftPad = 48.0;
  static const double _rightPad = 16.0;
  static const double _topPad = 12.0;
  static const double _bottomPad = 28.0;

  void _actualizarHover(Offset localPosition, double width) {
    if (widget.registros.isEmpty) return;
    final plotW = width - _leftPad - _rightPad;
    if (plotW <= 0) return;

    if (widget.registros.length == 1) {
      setState(() => _indiceHover = 0);
      return;
    }

    final relX = (localPosition.dx - _leftPad).clamp(0.0, plotW);
    final ratio = relX / plotW;
    final idx = (ratio * (widget.registros.length - 1)).round();
    setState(() {
      _indiceHover = idx.clamp(0, widget.registros.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final seleccionado = (_indiceHover != null &&
            _indiceHover! >= 0 &&
            _indiceHover! < widget.registros.length)
        ? widget.registros[_indiceHover!]
        : null;
    final valorSel = seleccionado == null
        ? null
        : (widget.esTemperatura
            ? seleccionado.temperatura
            : seleccionado.humedad);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              widget.titulo,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: widget.textMain,
              ),
            ),
            if (seleccionado != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: widget.colorLinea.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: widget.colorLinea.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  '${seleccionado.fechaLegible}  →  ${valorSel!.toStringAsFixed(2)} ${widget.unidad} (${seleccionado.estado})',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: widget.textMain,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            return MouseRegion(
              onHover: (e) =>
                  _actualizarHover(e.localPosition, constraints.maxWidth),
              onExit: (_) => setState(() => _indiceHover = null),
              child: GestureDetector(
                onTapDown: (d) =>
                    _actualizarHover(d.localPosition, constraints.maxWidth),
                child: SizedBox(
                  height: 170,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _LineaSerieCompletaPainter(
                      registros: widget.registros,
                      esTemperatura: widget.esTemperatura,
                      unidad: widget.unidad,
                      colorLinea: widget.colorLinea,
                      darkMode: widget.darkMode,
                      indiceHover: _indiceHover,
                      leftPad: _leftPad,
                      rightPad: _rightPad,
                      topPad: _topPad,
                      bottomPad: _bottomPad,
                    
                            esCamaraAcelerada: widget.esCamaraAcelerada,
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _LineaSerieCompletaPainter extends CustomPainter {
  final List<MedicionRegistro> registros;
  final bool esTemperatura;
  final String unidad;
  final Color colorLinea;
      final bool esCamaraAcelerada;
        final bool darkMode;
  final int? indiceHover;
  final double leftPad;
  final double rightPad;
  final double topPad;
  final double bottomPad;

  const _LineaSerieCompletaPainter({
    required this.registros,
    required this.esTemperatura,
    required this.unidad,
    required this.colorLinea,
        this.esCamaraAcelerada = false,
    required this.darkMode,
    required this.indiceHover,
    required this.leftPad,
    required this.rightPad,
    required this.topPad,
    required this.bottomPad,
  });

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset,
    TextStyle style, {
    TextAlign align = TextAlign.left,
    double maxWidth = 80,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: align,
    )..layout(maxWidth: maxWidth);
    tp.paint(canvas, offset);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final plotLeft = leftPad;
    final plotRight = size.width - rightPad;
    final plotTop = topPad;
    final plotBottom = size.height - bottomPad;
    final plotW = plotRight - plotLeft;
    final plotH = plotBottom - plotTop;

    final axisColor = darkMode ? Colors.white38 : Colors.black38;
    final gridColor = darkMode ? Colors.white12 : Colors.black12;
    final labelStyle = TextStyle(
      color: darkMode ? Colors.white70 : Colors.black54,
      fontSize: 10,
    );

    final axisPaint = Paint()
      ..color = axisColor
      ..strokeWidth = 1.2;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    canvas.drawLine(
      Offset(plotLeft, plotTop),
      Offset(plotLeft, plotBottom),
      axisPaint,
    );
    canvas.drawLine(
      Offset(plotLeft, plotBottom),
      Offset(plotRight, plotBottom),
      axisPaint,
    );

    if (registros.isEmpty || plotW <= 0 || plotH <= 0) return;

    final valores = registros
        .map((r) => esTemperatura ? r.temperatura : r.humedad)
        .toList();

    double minVal = valores.first;
    double maxVal = valores.first;
    for (final v in valores) {
      if (v < minVal) minVal = v;
      if (v > maxVal) maxVal = v;
    }
    if ((maxVal - minVal).abs() < 0.01) {
      minVal -= 1.0;
      maxVal += 1.0;
    } else {
      final margin = (maxVal - minVal) * 0.1;
      minVal -= margin;
      maxVal += margin;
    }
    final rango = maxVal - minVal;

    const int yTicks = 4;
    for (int t = 0; t <= yTicks; t++) {
      final frac = t / yTicks;
      final y = plotBottom - frac * plotH;
      final val = minVal + frac * rango;

      if (t > 0) {
        canvas.drawLine(
          Offset(plotLeft, y),
          Offset(plotRight, y),
          gridPaint,
        );
      }
      canvas.drawLine(
        Offset(plotLeft - 4, y),
        Offset(plotLeft, y),
        axisPaint,
      );
      _drawText(
        canvas,
        val.toStringAsFixed(1),
        Offset(2, y - 6),
        labelStyle,
        align: TextAlign.right,
        maxWidth: leftPad - 8,
      );
    }

    final points = <Offset>[];
    for (int i = 0; i < valores.length; i++) {
      final x = valores.length == 1
          ? plotLeft + plotW / 2
          : plotLeft + (i / (valores.length - 1)) * plotW;
      final normY = (valores[i] - minVal) / rango;
      final y = plotBottom - normY * plotH;
      points.add(Offset(x, y));
    }

    final int xTickCount = min(6, registros.length);
    for (int k = 0; k < xTickCount; k++) {
      final idx = xTickCount == 1
          ? 0
          : ((k / (xTickCount - 1)) * (registros.length - 1)).round();
      final pt = points[idx];
      canvas.drawLine(
        Offset(pt.dx, plotBottom),
        Offset(pt.dx, plotBottom + 4),
        axisPaint,
      );
      _drawText(
        canvas,
        registros[idx].horaCorta,
        Offset((pt.dx - 28).clamp(0.0, size.width - 58), plotBottom + 6),
        labelStyle,
        align: TextAlign.center,
        maxWidth: 58,
      );
    }

    if (points.length >= 2) {
          final path = Path()..moveTo(points.first.dx, points.first.dy);
          final areaPath = Path()
            ..moveTo(points.first.dx, plotBottom)
            ..lineTo(points.first.dx, points.first.dy);

          for (int i = 1; i < points.length; i++) {
            path.lineTo(points[i].dx, points[i].dy);
            areaPath.lineTo(points[i].dx, points[i].dy);
          }

          areaPath
            ..lineTo(points.last.dx, plotBottom)
            ..close();

          final fillPaint = Paint()
            ..color = colorLinea.withValues(alpha: 0.14)
            ..style = PaintingStyle.fill;

          final linePaint = Paint()
            ..color = colorLinea
            ..strokeWidth = 2.2
            ..style = PaintingStyle.stroke;

          canvas.drawPath(areaPath, fillPaint);
          canvas.drawPath(path, linePaint);
        }

        final pointFill = Paint()..style = PaintingStyle.fill;
        final pointBorder = Paint()
          ..color = darkMode ? const Color(0xFF1E1E1E) : Colors.white
          ..strokeWidth = 1.3
          ..style = PaintingStyle.stroke;

        final alertColor = esCamaraAcelerada ? hexToColor(kColorPrimaryHex) : hexToColor(kColorDangerHex);

        for (int i = 0; i < points.length; i++) {
          final isAlert = registros[i].esAlerta;
          final isHover = indiceHover == i;
          pointFill.color = isAlert ? (esCamaraAcelerada ? const Color(0xFF003DA5) : const Color(0xFFC8102E)) : (esCamaraAcelerada ? const Color(0xFFC8102E) : const Color(0xFF003DA5));
          final radius = isHover ? 5.5 : (points.length > 80 ? 2.5 : 3.5);
          canvas.drawCircle(points[i], radius, pointFill);
          canvas.drawCircle(points[i], radius, pointBorder);
        }

        if (indiceHover != null &&
        indiceHover! >= 0 &&
        indiceHover! < points.length) {
      final hp = points[indiceHover!];
      final guidePaint = Paint()
        ..color = colorLinea.withValues(alpha: 0.5)
        ..strokeWidth = 1.0;
      canvas.drawLine(
        Offset(hp.dx, plotTop),
        Offset(hp.dx, plotBottom),
        guidePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LineaSerieCompletaPainter oldDelegate) {
    return oldDelegate.registros != registros ||
        oldDelegate.colorLinea != colorLinea ||
            oldDelegate.esCamaraAcelerada != esCamaraAcelerada ||
        oldDelegate.darkMode != darkMode ||
        oldDelegate.indiceHover != indiceHover;
  }
}
