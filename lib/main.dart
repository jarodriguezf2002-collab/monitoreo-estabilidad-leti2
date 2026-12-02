import 'dart:convert';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:web/web.dart' as web;

const String kSupabaseUrl = "https://vzmnlkqdwuaiauznlijz.supabase.co";
const String kSupabaseKey = "sb_publishable_JrzuRZu5E5J7aopUX8_5ow_lupeOMX9";
const String kMsClientId = "6e29c539-1074-4a31-a206-7fa7d7fdb9bf";
const String kMsTenantId = "2f5a4c2b-1ce8-4b06-8a5c-7a77d7b80c9c";

const Color kPrimaryBlue = Color(0xFF003DA5);
const Color kDangerRed = Color(0xFFC8102E);
const Color kSuccessGreen = Color(0xFF28A745);
const Color kBgLight = Color(0xFFEDEDED);
const Color kBgDark = Color(0xFF121212);
const Color kCardDark = Color(0xFF1E1E1E);

void main() {
  runApp(const MonitoreoEstabilidadApp());
}

class MonitoreoEstabilidadApp extends StatefulWidget {
  const MonitoreoEstabilidadApp({super.key});

  @override
  State<MonitoreoEstabilidadApp> createState() => _MonitoreoEstabilidadAppState();
}

class _MonitoreoEstabilidadAppState extends State<MonitoreoEstabilidadApp> {
  bool _darkMode = false;

  void _toggleTheme() {
    setState(() {
      _darkMode = !_darkMode;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Monitoreo de Estabilidad - Grupo LETI',
      debugShowCheckedModeBanner: false,
      themeMode: _darkMode ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorSchemeSeed: kPrimaryBlue,
        scaffoldBackgroundColor: kBgLight,
        cardColor: Colors.white,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: kPrimaryBlue,
        scaffoldBackgroundColor: kBgDark,
        cardColor: kCardDark,
      ),
      home: DashboardScreen(
        darkMode: _darkMode,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}

class Medicion {
  final String fecha;
  final String camara;
  final double temperatura;
  final double humedad;
  final String estado;
  final DateTime? fechaDateTime;

  Medicion({
    required this.fecha,
    required this.camara,
    required this.temperatura,
    required this.humedad,
    required this.estado,
    required this.fechaDateTime,
  });

  bool get esAlerta {
    final norm = estado.trim().toLowerCase();
    return norm == 'alerta' || norm == 'alarma';
  }

  String get fechaLegible {
    if (fechaDateTime != null) {
      final d = fechaDateTime!.toLocal();
      final y = d.year.toString().padLeft(4, '0');
      final m = d.month.toString().padLeft(2, '0');
      final day = d.day.toString().padLeft(2, '0');
      final hh = d.hour.toString().padLeft(2, '0');
      final mm = d.minute.toString().padLeft(2, '0');
      final ss = d.second.toString().padLeft(2, '0');
      return '$y-$m-$day $hh:$mm:$ss';
    }
    return fecha.replaceFirst('T', ' ').split('.').first;
  }

  String get fechaYyyyMmDd {
    if (fechaDateTime != null) {
      final d = fechaDateTime!.toLocal();
      final y = d.year.toString().padLeft(4, '0');
      final m = d.month.toString().padLeft(2, '0');
      final day = d.day.toString().padLeft(2, '0');
      return '$y-$m-$day';
    }
    final matchIso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(fecha.trim());
    if (matchIso != null) {
      return '${matchIso.group(1)}-${matchIso.group(2)}-${matchIso.group(3)}';
    }
    return '';
  }

  static DateTime? _parseFecha(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return null;
    final isoTry = DateTime.tryParse(clean.replaceFirst(' ', 'T'));
    if (isoTry != null) return isoTry;
    final latMatch = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})(?:\s+(.*))?$').firstMatch(clean);
    if (latMatch != null) {
      final day = int.tryParse(latMatch.group(1)!) ?? 1;
      final month = int.tryParse(latMatch.group(2)!) ?? 1;
      final year = int.tryParse(latMatch.group(3)!) ?? 2026;
      return DateTime.tryParse(
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}',
      );
    }
    return null;
  }

  factory Medicion.fromJson(Map<String, dynamic> json) {
    final rawFecha = (json['fecha'] ?? '').toString();
    return Medicion(
      fecha: rawFecha,
      camara: (json['camara'] ?? '').toString(),
      temperatura: double.tryParse((json['temperatura'] ?? '').toString()) ?? 0.0,
      humedad: double.tryParse((json['humedad'] ?? '').toString()) ?? 0.0,
      estado: (json['estado'] ?? 'Normal').toString(),
      fechaDateTime: _parseFecha(rawFecha),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  final bool darkMode;
  final VoidCallback onToggleTheme;

  const DashboardScreen({
    super.key,
    required this.darkMode,
    required this.onToggleTheme,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<Medicion> _historial = [];
  bool _cargando = false;
  bool _exportando = false;
  String? _error;
  String _ultimaActualizacion = '--';

  bool _sesionIniciada = true;
  String _usuarioActivo = 'Operador LETI (SSO)';

  String _camaraFiltro = 'todas';
  String _vistaFiltro = 'todos';
  String _fechaDesde = '';
  String _fechaHasta = '';

  int _paginaActual = 1;
  int _registrosPorPagina = 10;

  @override
  void initState() {
    super.initState();
    _cargarDatos();
  }

  Future<void> _cargarDatos() async {
    setState(() {
      _cargando = true;
      _error = null;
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

      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final List<dynamic> data = jsonDecode(resp.body) as List<dynamic>;
        final lista = data
            .map((e) => Medicion.fromJson(e as Map<String, dynamic>))
            .toList();

        setState(() {
          _historial = lista;
          _paginaActual = 1;
          _ultimaActualizacion = DateTime.now().toString().split('.').first;
        });
      } else {
        setState(() {
          _error = 'Error Supabase (${resp.statusCode}): ${resp.body}';
        });
      }
    } catch (e) {
      setState(() {
        _error = 'Error conectando con Supabase: $e';
      });
    } finally {
      setState(() {
        _cargando = false;
      });
    }
  }

  Medicion? _ultimaPorCamara(String nombreCamara) {
    for (final item in _historial) {
      if (item.camara == nombreCamara) return item;
    }
    return null;
  }

  List<Medicion> get _filtrados {
    return _historial.where((item) {
      if (_camaraFiltro != 'todas' && item.camara != _camaraFiltro) {
        return false;
      }
      if (_vistaFiltro == 'alarmas' && !item.esAlerta) {
        return false;
      }
      final fItem = item.fechaYyyyMmDd;
      if (_fechaDesde.isNotEmpty && (fItem.isEmpty || fItem.compareTo(_fechaDesde) < 0)) {
        return false;
      }
      if (_fechaHasta.isNotEmpty && (fItem.isEmpty || fItem.compareTo(_fechaHasta) > 0)) {
        return false;
      }
      return true;
    }).toList();
  }

  Map<String, double?> _minMaxCamara(String nombreCamara, List<Medicion> base) {
    final items = base.where((m) => m.camara == nombreCamara).toList();
    if (items.isEmpty) {
      return {'tMin': null, 'tMax': null, 'hMin': null, 'hMax': null};
    }
    double tMin = items.first.temperatura;
    double tMax = items.first.temperatura;
    double hMin = items.first.humedad;
    double hMax = items.first.humedad;

    for (final m in items) {
      if (m.temperatura < tMin) tMin = m.temperatura;
      if (m.temperatura > tMax) tMax = m.temperatura;
      if (m.humedad < hMin) hMin = m.humedad;
      if (m.humedad > hMax) hMax = m.humedad;
    }
    return {'tMin': tMin, 'tMax': tMax, 'hMin': hMin, 'hMax': hMax};
  }

  void _limpiarFiltros() {
    setState(() {
      _camaraFiltro = 'todas';
      _vistaFiltro = 'todos';
      _fechaDesde = '';
      _fechaHasta = '';
      _paginaActual = 1;
    });
  }

  Future<void> _seleccionarFecha({required bool esInicio}) async {
    final inicial = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: DateTime(2023),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      final formatted =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      setState(() {
        if (esInicio) {
          _fechaDesde = formatted;
        } else {
          _fechaHasta = formatted;
        }
        _paginaActual = 1;
      });
    }
  }

  void _descargarBytesWeb(Uint8List bytes, String nombreArchivo, String mimeType) {
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: mimeType),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
    anchor.href = url;
    anchor.download = nombreArchivo;
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
  }

  String _selloArchivo() {
    final now = DateTime.now();
    return '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _exportarExcel(List<Medicion> datos) async {
    if (datos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay registros filtrados para exportar a Excel.')),
      );
      return;
    }

    setState(() => _exportando = true);
    try {
      final workbook = xl.Excel.createExcel();
      const sheetName = 'Monitoreo_Estabilidad';
      final defaultSheet = workbook.getDefaultSheet();
      if (defaultSheet != null && defaultSheet != sheetName) {
        workbook.rename(defaultSheet, sheetName);
      }
      final sheet = workbook[sheetName];

      final statsNat = _minMaxCamara('Cámara Natural', datos);
      final statsAce = _minMaxCamara('Cámara Acelerada', datos);

      sheet.appendRow([xl.TextCellValue('REPORTE DE MONITOREO DE ESTABILIDAD - GRUPO LETI')]);
      sheet.appendRow([
        xl.TextCellValue('Generado:'),
        xl.TextCellValue(DateTime.now().toString().split('.').first),
        xl.TextCellValue('Usuario:'),
        xl.TextCellValue(_usuarioActivo),
      ]);
      sheet.appendRow([
        xl.TextCellValue('Filtro Cámara:'),
        xl.TextCellValue(_camaraFiltro),
        xl.TextCellValue('Filtro Eventos:'),
        xl.TextCellValue(_vistaFiltro == 'alarmas' ? 'Solo Alarmas' : 'Todos los Eventos'),
      ]);
      sheet.appendRow([
        xl.TextCellValue('Rango Fechas:'),
        xl.TextCellValue('${_fechaDesde.isEmpty ? 'Inicio' : _fechaDesde} a ${_fechaHasta.isEmpty ? 'Actual' : _fechaHasta}'),
        xl.TextCellValue('Total Registros:'),
        xl.IntCellValue(datos.length),
      ]);
      sheet.appendRow([xl.TextCellValue('')]);

      sheet.appendRow([
        xl.TextCellValue('RESUMEN ESTADÍSTICO'),
        xl.TextCellValue('Temp Mín (°C)'),
        xl.TextCellValue('Temp Máx (°C)'),
        xl.TextCellValue('Hum Mín (%)'),
        xl.TextCellValue('Hum Máx (%)'),
      ]);
      sheet.appendRow([
        xl.TextCellValue('Cámara Natural'),
        xl.TextCellValue(statsNat['tMin']?.toStringAsFixed(1) ?? '--'),
        xl.TextCellValue(statsNat['tMax']?.toStringAsFixed(1) ?? '--'),
        xl.TextCellValue(statsNat['hMin']?.toStringAsFixed(1) ?? '--'),
        xl.TextCellValue(statsNat['hMax']?.toStringAsFixed(1) ?? '--'),
      ]);
      sheet.appendRow([
        xl.TextCellValue('Cámara Acelerada'),
        xl.TextCellValue(statsAce['tMin']?.toStringAsFixed(1) ?? '--'),
        xl.TextCellValue(statsAce['tMax']?.toStringAsFixed(1) ?? '--'),
        xl.TextCellValue(statsAce['hMin']?.toStringAsFixed(1) ?? '--'),
        xl.TextCellValue(statsAce['hMax']?.toStringAsFixed(1) ?? '--'),
      ]);
      sheet.appendRow([xl.TextCellValue('')]);

      sheet.appendRow([
        xl.TextCellValue('Fecha y Hora'),
        xl.TextCellValue('Cámara'),
        xl.TextCellValue('Temperatura (°C)'),
        xl.TextCellValue('Humedad (%)'),
        xl.TextCellValue('Estado'),
      ]);

      for (final m in datos) {
        sheet.appendRow([
          xl.TextCellValue(m.fechaLegible),
          xl.TextCellValue(m.camara),
          xl.DoubleCellValue(m.temperatura),
          xl.DoubleCellValue(m.humedad),
          xl.TextCellValue(m.estado),
        ]);
      }

      final encoded = workbook.encode();
      if (encoded != null) {
        _descargarBytesWeb(
          Uint8List.fromList(encoded),
          'Reporte_Estabilidad_LETI_${_selloArchivo()}.xlsx',
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Excel descargado (${datos.length} registros).')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al generar Excel: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  Future<void> _exportarPdf(List<Medicion> datos) async {
    if (datos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay registros filtrados para exportar a PDF.')),
      );
      return;
    }

    setState(() => _exportando = true);
    try {
      final doc = pw.Document();
      final statsNat = _minMaxCamara('Cámara Natural', datos);
      final statsAce = _minMaxCamara('Cámara Acelerada', datos);
      final azulLeti = PdfColor.fromInt(0xFF003DA5);
      final rojoAlerta = PdfColor.fromInt(0xFFC8102E);
      final verdeOk = PdfColor.fromInt(0xFF28A745);

      String fmtStat(double? v, String u) => v == null ? '-- $u' : '${v.toStringAsFixed(1)} $u';

      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          header: (ctx) => pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 8),
            decoration: pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: azulLeti, width: 2)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'MONITOREO DE ESTABILIDAD - GRUPO LETI',
                      style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                        color: azulLeti,
                      ),
                    ),
                    pw.Text(
                      'Control de Temperatura y Humedad Relativa',
                      style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                    ),
                  ],
                ),
                pw.Text(
                  'Pág. ${ctx.pageNumber} / ${ctx.pagesCount}',
                  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                ),
              ],
            ),
          ),
          build: (ctx) => [
            pw.SizedBox(height: 10),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Parámetros del Reporte',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: azulLeti, fontSize: 10),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Fecha de emisión: ${DateTime.now().toString().split('.').first}   |   Usuario: $_usuarioActivo',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                  pw.Text(
                    'Cámara: $_camaraFiltro   |   Vista: ${_vistaFiltro == 'alarmas' ? 'Solo Alarmas' : 'Todos los Eventos'}   |   Período: ${_fechaDesde.isEmpty ? 'Inicio' : _fechaDesde} a ${_fechaHasta.isEmpty ? 'Actual' : _fechaHasta}   |   Registros: ${datos.length}',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 10),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
                fontSize: 9,
              ),
              headerDecoration: pw.BoxDecoration(color: azulLeti),
              cellStyle: const pw.TextStyle(fontSize: 9),
              headers: ['Cámara', 'Temp Mín', 'Temp Máx', 'Hum Mín', 'Hum Máx'],
              data: [
                [
                  'Cámara Natural',
                  fmtStat(statsNat['tMin'], '°C'),
                  fmtStat(statsNat['tMax'], '°C'),
                  fmtStat(statsNat['hMin'], '%'),
                  fmtStat(statsNat['hMax'], '%'),
                ],
                [
                  'Cámara Acelerada',
                  fmtStat(statsAce['tMin'], '°C'),
                  fmtStat(statsAce['tMax'], '°C'),
                  fmtStat(statsAce['hMin'], '%'),
                  fmtStat(statsAce['hMax'], '%'),
                ],
              ],
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'Detalle de Mediciones Registradas',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: azulLeti),
            ),
            pw.SizedBox(height: 6),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              columnWidths: {
                0: const pw.FlexColumnWidth(2.4),
                1: const pw.FlexColumnWidth(2.1),
                2: const pw.FlexColumnWidth(1.4),
                3: const pw.FlexColumnWidth(1.3),
                4: const pw.FlexColumnWidth(1.3),
              },
              children: [
                pw.TableRow(
                  decoration: pw.BoxDecoration(color: azulLeti),
                  children: ['Fecha y Hora', 'Cámara', 'Temperatura', 'Humedad', 'Estado']
                      .map(
                        (h) => pw.Padding(
                          padding: const pw.EdgeInsets.all(5),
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
                ...datos.map(
                  (m) => pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: m.esAlerta ? PdfColor.fromInt(0xFFFFF2F2) : PdfColors.white,
                    ),
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(m.fechaLegible, style: const pw.TextStyle(fontSize: 8)),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(m.camara, style: const pw.TextStyle(fontSize: 8)),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text('${m.temperatura} °C', style: const pw.TextStyle(fontSize: 8)),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text('${m.humedad} %', style: const pw.TextStyle(fontSize: 8)),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(
                          m.estado,
                          style: pw.TextStyle(
                            fontSize: 8,
                            fontWeight: pw.FontWeight.bold,
                            color: m.esAlerta ? rojoAlerta : verdeOk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      );

      final bytes = await doc.save();
      _descargarBytesWeb(
        bytes,
        'Reporte_Estabilidad_LETI_${_selloArchivo()}.pdf',
        'application/pdf',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF descargado (${datos.length} registros).')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al generar PDF: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_sesionIniciada) {
      return _buildPantallaLogin();
    }

    final filtrados = _filtrados;
    final ultimaNat = _ultimaPorCamara('Cámara Natural');
    final ultimaAce = _ultimaPorCamara('Cámara Acelerada');
    final mostrarNat = _camaraFiltro == 'todas' || _camaraFiltro == 'Cámara Natural';
    final mostrarAce = _camaraFiltro == 'todas' || _camaraFiltro == 'Cámara Acelerada';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: kPrimaryBlue,
        foregroundColor: Colors.white,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'MONITOREO DE ESTABILIDAD',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              'Control de Temperatura y Humedad Relativa - Grupo LETI',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Center(
              child: Text(
                _usuarioActivo,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Modo Oscuro / Claro',
            onPressed: widget.onToggleTheme,
            icon: Icon(widget.darkMode ? Icons.light_mode : Icons.dark_mode),
          ),
          TextButton.icon(
            onPressed: () => setState(() => _sesionIniciada = false),
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            icon: const Icon(Icons.logout, size: 18),
            label: const Text('Salir'),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: FilledButton.icon(
              onPressed: _cargando ? null : _cargarDatos,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                foregroundColor: Colors.white,
              ),
              icon: _cargando
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.refresh),
              label: Text(_cargando ? 'Actualizando...' : 'Actualizar'),
            ),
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
                _buildBarraControles(),
                const SizedBox(height: 16),
                if (_error != null)
                  Card(
                    color: kDangerRed.withValues(alpha: 0.12),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: kDangerRed,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                _buildGridTarjetas(
                  mostrarNat: mostrarNat,
                  mostrarAce: mostrarAce,
                  ultimaNat: ultimaNat,
                  ultimaAce: ultimaAce,
                  filtrados: filtrados,
                ),
                const SizedBox(height: 16),
                _buildSeccionGraficas(
                  filtrados: filtrados,
                  mostrarNat: mostrarNat,
                  mostrarAce: mostrarAce,
                ),
                const SizedBox(height: 16),
                _buildTablaEventos(filtrados),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPantallaLogin() {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [kPrimaryBlue, Color(0xFF666666)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Card(
            elevation: 8,
            margin: const EdgeInsets.all(24),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Iniciar sesión',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: kPrimaryBlue,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Accede con tu cuenta corporativa de Laboratorios LETI.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tenant: $kMsTenantId\nClient: ${kMsClientId.substring(0, 8)}...',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: kPrimaryBlue,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        setState(() {
                          _usuarioActivo = 'Usuario Microsoft LETI';
                          _sesionIniciada = true;
                        });
                        _cargarDatos();
                      },
                      child: const Text(
                        'INICIAR SESIÓN CON MICROSOFT',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBarraControles() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Wrap(
          spacing: 12,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Última actualización: $_ultimaActualizacion'),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<String>(
                  value: _camaraFiltro,
                  items: const [
                    DropdownMenuItem(value: 'todas', child: Text('Todas las Cámaras')),
                    DropdownMenuItem(value: 'Cámara Natural', child: Text('Cámara Natural')),
                    DropdownMenuItem(value: 'Cámara Acelerada', child: Text('Cámara Acelerada')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _camaraFiltro = val;
                        _paginaActual = 1;
                      });
                    }
                  },
                ),
                OutlinedButton.icon(
                  onPressed: () => _seleccionarFecha(esInicio: true),
                  icon: const Icon(Icons.calendar_today, size: 15),
                  label: Text(_fechaDesde.isEmpty ? 'Desde: --' : 'Desde: $_fechaDesde'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _seleccionarFecha(esInicio: false),
                  icon: const Icon(Icons.event, size: 15),
                  label: Text(_fechaHasta.isEmpty ? 'Hasta: --' : 'Hasta: $_fechaHasta'),
                ),
                DropdownButton<String>(
                  value: _vistaFiltro,
                  items: const [
                    DropdownMenuItem(value: 'todos', child: Text('Todos los Eventos')),
                    DropdownMenuItem(value: 'alarmas', child: Text('Solo Alarmas')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _vistaFiltro = val;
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
          ],
        ),
      ),
    );
  }

  Widget _buildGridTarjetas({
    required bool mostrarNat,
    required bool mostrarAce,
    required Medicion? ultimaNat,
    required Medicion? ultimaAce,
    required List<Medicion> filtrados,
  }) {
    final tarjetas = <Widget>[
      if (mostrarNat)
        _buildTarjetaCamara(
          titulo: 'Cámara Natural',
          actual: ultimaNat,
          stats: _minMaxCamara('Cámara Natural', filtrados),
        ),
      if (mostrarAce)
        _buildTarjetaCamara(
          titulo: 'Cámara Acelerada',
          actual: ultimaAce,
          stats: _minMaxCamara('Cámara Acelerada', filtrados),
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth > 720 && tarjetas.length == 2) {
          return Row(
            children: [
              Expanded(child: tarjetas[0]),
              const SizedBox(width: 16),
              Expanded(child: tarjetas[1]),
            ],
          );
        }
        return Column(
          children: tarjetas
              .map((w) => Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: w,
                  ))
              .toList(),
        );
      },
    );
  }

  Widget _buildTarjetaCamara({
    required String titulo,
    required Medicion? actual,
    required Map<String, double?> stats,
  }) {
    final esAlerta = actual?.esAlerta ?? false;
    final textoEstado = (actual?.estado ?? 'Normal').toUpperCase();
    final fmt = (double? v, String unit) =>
        v == null ? '-- $unit' : '${v.toStringAsFixed(1)} $unit';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              titulo,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: kPrimaryBlue,
              ),
            ),
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      const Text('TEMPERATURA ACTUAL', style: TextStyle(fontSize: 11)),
                      const SizedBox(height: 4),
                      Text(
                        actual == null ? '-- °C' : '${actual.temperatura} °C',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      const Text('HUMEDAD ACTUAL', style: TextStyle(fontSize: 11)),
                      const SizedBox(height: 4),
                      Text(
                        actual == null ? '-- %' : '${actual.humedad} %',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: widget.darkMode ? Colors.black26 : kBgLight,
                borderRadius: BorderRadius.circular(8),
                border: const Border(left: BorderSide(color: kPrimaryBlue, width: 4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'MÍNIMOS Y MÁXIMOS (FILTRADOS)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: kPrimaryBlue,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Temp Mín: ${fmt(stats['tMin'], '°C')}  |  Temp Máx: ${fmt(stats['tMax'], '°C')}'),
                  Text('Hum Mín: ${fmt(stats['hMin'], '%')}  |  Hum Máx: ${fmt(stats['hMax'], '%')}'),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: esAlerta
                    ? kDangerRed.withValues(alpha: 0.15)
                    : kSuccessGreen.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              alignment: Alignment.center,
              child: Text(
                textoEstado,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: esAlerta ? kDangerRed : kSuccessGreen,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSeccionGraficas({
    required List<Medicion> filtrados,
    required bool mostrarNat,
    required bool mostrarAce,
  }) {
    final natItems = filtrados.where((m) => m.camara == 'Cámara Natural').toList().reversed.toList();
    final aceItems = filtrados.where((m) => m.camara == 'Cámara Acelerada').toList().reversed.toList();

    final tarjetasGraficas = <Widget>[
      if (mostrarNat)
        _buildTarjetaGrafica(
          titulo: 'Temperatura - Cámara Natural (°C)',
          valores: natItems.map((e) => e.temperatura).toList(),
          colorLinea: kPrimaryBlue,
        ),
      if (mostrarAce)
        _buildTarjetaGrafica(
          titulo: 'Temperatura - Cámara Acelerada (°C)',
          valores: aceItems.map((e) => e.temperatura).toList(),
          colorLinea: kDangerRed,
        ),
      if (mostrarNat)
        _buildTarjetaGrafica(
          titulo: 'Humedad - Cámara Natural (%)',
          valores: natItems.map((e) => e.humedad).toList(),
          colorLinea: kPrimaryBlue,
        ),
      if (mostrarAce)
        _buildTarjetaGrafica(
          titulo: 'Humedad - Cámara Acelerada (%)',
          valores: aceItems.map((e) => e.humedad).toList(),
          colorLinea: kDangerRed,
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final dosColumnas = constraints.maxWidth > 760;
        if (!dosColumnas) {
          return Column(
            children: tarjetasGraficas
                .map((w) => Padding(padding: const EdgeInsets.only(bottom: 12), child: w))
                .toList(),
          );
        }

        final filas = <Widget>[];
        for (int i = 0; i < tarjetasGraficas.length; i += 2) {
          final izq = tarjetasGraficas[i];
          final der = (i + 1 < tarjetasGraficas.length) ? tarjetasGraficas[i + 1] : null;
          filas.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Expanded(child: izq),
                  const SizedBox(width: 12),
                  Expanded(child: der ?? const SizedBox.shrink()),
                ],
              ),
            ),
          );
        }
        return Column(children: filas);
      },
    );
  }

  Widget _buildTarjetaGrafica({
    required String titulo,
    required List<double> valores,
    required Color colorLinea,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              titulo,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimaryBlue),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 170,
              child: valores.length < 2
                  ? const Center(child: Text('Sin suficientes puntos para graficar'))
                  : CustomPaint(
                      painter: _LineaSeriePainter(
                        valores: valores,
                        colorLinea: colorLinea,
                        darkMode: widget.darkMode,
                      ),
                      child: Container(),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTablaEventos(List<Medicion> eventos) {
    final totalRegistros = eventos.length;
    final totalPaginas = math.max(1, (totalRegistros / _registrosPorPagina).ceil());
    final paginaSegura = _paginaActual.clamp(1, totalPaginas);
    final inicio = (paginaSegura - 1) * _registrosPorPagina;
    final fin = math.min(inicio + _registrosPorPagina, totalRegistros);
    final visibles = eventos.sublist(inicio, fin);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 10,
              children: [
                Text(
                  _vistaFiltro == 'alarmas'
                      ? 'Historial Exclusivo de Alarmas (Filtrado)'
                      : 'Historial de Todos los Eventos (Filtrado)',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: kPrimaryBlue,
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: kSuccessGreen),
                      onPressed: _exportando ? null : () => _exportarExcel(eventos),
                      icon: const Icon(Icons.table_chart, size: 16),
                      label: Text(_exportando ? 'Generando...' : 'Exportar Excel'),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: kDangerRed),
                      onPressed: _exportando ? null : () => _exportarPdf(eventos),
                      icon: const Icon(Icons.picture_as_pdf, size: 16),
                      label: Text(_exportando ? 'Generando...' : 'Exportar PDF'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (visibles.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text('No hay registros en este período con el filtro seleccionado.'),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: const [
                    DataColumn(label: Text('Fecha y Hora')),
                    DataColumn(label: Text('Cámara')),
                    DataColumn(label: Text('Temperatura')),
                    DataColumn(label: Text('Humedad')),
                    DataColumn(label: Text('Estado')),
                  ],
                  rows: visibles.map((m) {
                    return DataRow(
                      cells: [
                        DataCell(Text(m.fechaLegible)),
                        DataCell(Text(m.camara)),
                        DataCell(Text('${m.temperatura} °C')),
                        DataCell(Text('${m.humedad} %')),
                        DataCell(
                          Text(
                            m.estado,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: m.esAlerta ? kDangerRed : kSuccessGreen,
                            ),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8,
              children: [
                Text(
                  'Mostrando página $paginaSegura de $totalPaginas (Total: $totalRegistros registros)',
                  style: const TextStyle(fontSize: 12),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: paginaSegura > 1
                          ? () => setState(() => _paginaActual = paginaSegura - 1)
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text('$paginaSegura / $totalPaginas'),
                    IconButton(
                      onPressed: paginaSegura < totalPaginas
                          ? () => setState(() => _paginaActual = paginaSegura + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<int>(
                      value: _registrosPorPagina,
                      items: const [10, 25, 50, 100]
                          .map((n) => DropdownMenuItem(value: n, child: Text('$n / pág')))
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

class _LineaSeriePainter extends CustomPainter {
  final List<double> valores;
  final Color colorLinea;
  final bool darkMode;

  _LineaSeriePainter({
    required this.valores,
    required this.colorLinea,
    required this.darkMode,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final minVal = valores.reduce(math.min);
    final maxVal = valores.reduce(math.max);
    final rango = (maxVal - minVal).abs() < 0.001 ? 1.0 : (maxVal - minVal);

    final gridPaint = Paint()
      ..color = (darkMode ? Colors.white24 : Colors.black12)
      ..strokeWidth = 1;

    for (int i = 0; i <= 4; i++) {
      final y = size.height * (i / 4);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final path = Path();
    final areaPath = Path();

    for (int i = 0; i < valores.length; i++) {
      final x = (i / (valores.length - 1)) * size.width;
      final normY = (valores[i] - minVal) / rango;
      final y = size.height - (normY * (size.height - 20) + 10);

      if (i == 0) {
        path.moveTo(x, y);
        areaPath.moveTo(x, size.height);
        areaPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        areaPath.lineTo(x, y);
      }
    }

    areaPath.lineTo(size.width, size.height);
    areaPath.close();

    final fillPaint = Paint()
      ..color = colorLinea.withValues(alpha: 0.14)
      ..style = PaintingStyle.fill;

    final linePaint = Paint()
      ..color = colorLinea
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    canvas.drawPath(areaPath, fillPaint);
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant _LineaSeriePainter oldDelegate) {
    return oldDelegate.valores != valores ||
        oldDelegate.colorLinea != colorLinea ||
        oldDelegate.darkMode != darkMode;
  }
}
