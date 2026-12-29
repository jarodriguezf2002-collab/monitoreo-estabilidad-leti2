import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import '../estado.dart';
import '../modelos.dart';
import '../reportes/datos_reporte.dart';
import '../reportes/reporte_excel.dart';
import '../reportes/reporte_pdf.dart';
import '../web_util.dart';
import '../widgets/comunes.dart';
import '../widgets/grafica.dart';

class PantallaPanel extends StatefulWidget {
  const PantallaPanel({super.key});
  @override
  State<PantallaPanel> createState() => _PantallaPanelState();
}

class _PantallaPanelState extends State<PantallaPanel> {
  static const _vistas = {'todos': 'Todos los eventos', 'alertas': 'Solo fuera de rango', 'normales': 'Solo dentro de rango'};
  String _camara = 'todas', _vista = 'todos';
  int _pagina = 0, _porPagina = 10;
  bool _exportando = false, _generando = false;

  bool _pasa(Lectura l) =>
      (_camara == 'todas' || l.camara == _camara) && (_vista == 'todos' || l.esAlerta == (_vista == 'alertas'));

  Future<void> _elegirFecha(EstadoApp e, bool inicio) async {
    final hoy = aHoraVenezuela(DateTime.now());
    final d = await showDatePicker(
      context: context, firstDate: DateTime(2020), lastDate: DateTime(hoy.year, hoy.month, hoy.day),
      initialDate: (inicio ? e.desde : e.hasta) ?? DateTime(hoy.year, hoy.month, hoy.day),
      helpText: inicio ? 'Desde el día' : 'Hasta el día',
    );
    if (d == null) return;
    var desde = inicio ? d : e.desde, hasta = inicio ? e.hasta : d;
    if (desde != null && hasta != null && desde.isAfter(hasta)) inicio ? hasta = desde : desde = hasta;
    _pagina = 0;
    e.filtrarFechas(desde, hasta);
  }

  Future<void> _exportar(EstadoApp e, bool pdf) async {
    setState(() => _exportando = true);
    try {
      final todas = await e.lecturasReporte();
      final filas = todas.where(_pasa).toList();
      if (!mounted) return;
      if (filas.isEmpty) return avisar(context, 'No hay mediciones con este filtro para exportar.', error: true);
      final (al, ac, pu) = e.api == null ? (<Alarma>[], <Acceso>[], <EventoPuerta>[]) : await e.historial(5000);
      final camaras = _camara == 'todas' ? kCamaras : [_camara];
      final d = DatosReporte(
        lecturas: filas,
        alarmas: al.where((a) => camaras.contains(a.camara)).toList(),
        accesos: ac,
        puertas: pu.where((p) => camaras.contains(p.camara)).toList(),
        parametros: e.parametros,
        camaras: camaras,
        usuario: e.usuario!.etiqueta,
        periodo: _periodo(e) + (todas.length >= kMaxReporte ? ' (limitado a las $kMaxReporte más recientes)' : ''),
        vista: _vistas[_vista]!,
        simulacion: e.esSimulacion,
        emitido: e.ahora,
        logo: (await rootBundle.load('assets/logo_leti.png')).buffer.asUint8List(),
        letra: await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
        letraNegrita: await rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
      );
      // Deja pintar el indicador antes del trabajo pesado.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (pdf) {
        descargar(await generarPdf(d), 'Reporte_${d.codigo}.pdf', 'application/pdf');
      } else {
        descargar(generarExcel(d), 'Reporte_${d.codigo}.xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
      }
      if (mounted) avisar(context, 'Reporte ${d.codigo} descargado con ${filas.length} mediciones.');
    } catch (x) {
      if (mounted) avisar(context, 'No se pudo generar el reporte: $x', error: true);
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  Future<void> _generar(EstadoApp e) async {
    setState(() => _generando = true);
    var nuevas = <Lectura>[];
    final error = await e.hacer((api) async {
      final r = await api.enviar('/mediciones-aleatorias') as Map<String, dynamic>;
      nuevas = [for (final l in r['mediciones'] as List) Lectura.fromJson(l as Map<String, dynamic>)];
    });
    if (!mounted) return;
    setState(() {
      _generando = false;
      _pagina = 0;
      if (error == null) {
        _camara = 'todas';
        _vista = 'todos';
      }
    });
    if (error != null) return avisar(context, error, error: true);
    // Quedan como simulación: se muestra ese origen, sin un filtro de fecha que las oculte.
    if (e.desde != null || e.hasta != null) e.filtrarFechas(null, null);
    e.elegirOrigen(kSimulacion);
    final fuera = nuevas.where((l) => l.esAlerta).length;
    avisar(context,
        '${[for (final l in nuevas) '${l.camara}: ${l.temperatura.toStringAsFixed(1)} °C y ${l.humedad.toStringAsFixed(1)} %'].join('. ')}. '
        '${fuera == 0 ? 'Todo en rango.' : fuera == 1 ? 'Una cámara quedó fuera de rango.' : 'Ambas cámaras quedaron fuera de rango.'}');
  }

  String _periodo(EstadoApp e) {
    if (e.desde == null && e.hasta == null) return 'Todo el histórico';
    if (e.desde == null) return 'Hasta ${soloFecha(e.hasta!)}';
    return 'Desde ${soloFecha(e.desde!)}${e.hasta == null ? '' : ' hasta ${soloFecha(e.hasta!)}'}';
  }

  @override
  Widget build(BuildContext context) {
    final e = Ambito.de(context);
    final filas = e.lecturas.where(_pasa).toList();
    final camaras = _camara == 'todas' ? kCamaras : [_camara];
    return Pagina(children: [
      _filtros(e, filas.isEmpty),
      LayoutBuilder(builder: (_, c) => _rejilla(c.maxWidth, [for (final x in camaras) _TarjetaCamara(x)])),
      if (e.truncado)
        const Aviso('Se muestran las $kMaxPanel mediciones más recientes. Filtra por fecha para ver las anteriores.'),
      if (e.cargando)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
      else ...[
        LayoutBuilder(builder: (_, c) {
          return _rejilla(c.maxWidth, [
            for (final x in camaras)
              for (final t in const [true, false])
                Seccion(
                  titulo: '$x: ${t ? 'temperatura (°C)' : 'humedad (%)'}',
                  child: Grafica(serie: filas.where((l) => l.camara == x).toList().reversed.toList(), temperatura: t, puertas: e.puertas),
                ),
          ]);
        }),
        _tabla(filas),
      ],
    ]);
  }

  Widget _rejilla(double ancho, List<Widget> hijos) {
    final n = ancho >= 820 ? 2 : 1;
    return Column(spacing: 16, children: [
      for (var i = 0; i < hijos.length; i += n)
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
            for (final h in hijos.sublist(i, min(i + n, hijos.length))) Expanded(child: h),
          ]),
        ),
    ]);
  }

  Widget _filtros(EstadoApp e, bool vacio) {
    Widget lista(String etiqueta, String valor, Map<String, String> op, ValueChanged<String> f) => SizedBox(
          width: 210,
          child: DropdownButtonFormField<String>(
            initialValue: valor,
            isExpanded: true,
            decoration: InputDecoration(labelText: etiqueta),
            items: [for (final o in op.entries) DropdownMenuItem(value: o.key, child: Text(o.value, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() {
              f(v!);
              _pagina = 0;
            }),
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          lista('Cámara', _camara, {'todas': 'Todas las cámaras', for (final c in kCamaras) c: c}, (v) => _camara = v),
          lista('Mediciones', _vista, _vistas, (v) => _vista = v),
          OutlinedButton.icon(
            onPressed: () => _elegirFecha(e, true), icon: const Icon(Icons.calendar_today, size: 18),
            label: Text(e.desde == null ? 'Desde' : 'Desde ${soloFecha(e.desde!)}'),
          ),
          OutlinedButton.icon(
            onPressed: () => _elegirFecha(e, false), icon: const Icon(Icons.calendar_today, size: 18),
            label: Text(e.hasta == null ? 'Hasta' : 'Hasta ${soloFecha(e.hasta!)}'),
          ),
          if (e.desde != null || e.hasta != null) TextButton(onPressed: () => e.filtrarFechas(null, null), child: const Text('Quitar fechas')),
          FilledButton.icon(
            onPressed: _exportando || vacio ? null : () => _exportar(e, false), icon: const Icon(Icons.table_chart_outlined, size: 18), label: const Text('Excel'),
          ),
          FilledButton.icon(
            onPressed: _exportando || vacio ? null : () => _exportar(e, true), icon: const Icon(Icons.picture_as_pdf_outlined, size: 18), label: const Text('PDF'),
          ),
          if (e.api != null && e.usuario!.puedeOperar)
            Tooltip(
              message: 'Registra una medición al azar en cada cámara, marcada como simulación',
              child: OutlinedButton.icon(
                onPressed: _generando ? null : () => _generar(e),
                icon: const Icon(Icons.casino_outlined, size: 18), label: const Text('Generar mediciones'),
              ),
            ),
          if (_exportando) const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3)),
        ]),
      ),
    );
  }

  Widget _tabla(List<Lectura> filas) {
    final paginas = max(1, (filas.length / _porPagina).ceil());
    final p = min(_pagina, paginas - 1);
    return Seccion(
      titulo: 'Registro de mediciones',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Tabla(
          vacia: 'No hay mediciones con este filtro.',
          columnas: const ['Fecha y hora', 'Cámara', 'Temperatura', 'Humedad', 'Condición'],
          filas: [
            for (final l in filas.skip(p * _porPagina).take(_porPagina))
              [
                Text(fechaHora(l.fecha), style: cifras),
                Text(l.camara),
                Text('${l.temperatura.toStringAsFixed(1)} °C', style: l.tempFuera ? _rojo : cifras),
                Text('${l.humedad.toStringAsFixed(1)} %', style: l.humFuera ? _rojo : cifras),
                Text(l.condicion, style: l.esAlerta ? _rojo : null),
              ],
          ],
        ),
        const SizedBox(height: 8),
        Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
          Text('${filas.length} mediciones'),
          DropdownButton<int>(
            value: _porPagina, underline: const SizedBox(),
            items: [for (final n in const [10, 25, 50]) DropdownMenuItem(value: n, child: Text('$n por página'))],
            onChanged: (n) => setState(() {
              _porPagina = n!;
              _pagina = 0;
            }),
          ),
          IconButton(onPressed: p == 0 ? null : () => setState(() => _pagina = p - 1), icon: const Icon(Icons.chevron_left), tooltip: 'Página anterior'),
          Text('${p + 1} de $paginas'),
          IconButton(onPressed: p >= paginas - 1 ? null : () => setState(() => _pagina = p + 1), icon: const Icon(Icons.chevron_right), tooltip: 'Página siguiente'),
        ]),
      ]),
    );
  }
}

TextStyle get _rojo => Tono.alerta.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

class _TarjetaCamara extends StatelessWidget {
  final String camara;
  const _TarjetaCamara(this.camara);

  @override
  Widget build(BuildContext context) {
    final e = Ambito.de(context), l = e.ultimas[camara], p = e.parametros[camara] ?? Parametro.originales[camara]!;
    final puerta = e.puertasAbiertas.where((x) => x.camara == camara).firstOrNull;
    final vieja = l != null && e.ahora.difference(l.fecha) > const Duration(minutes: 30);
    Widget dato(String nombre, double? v, String u, double lo, double hi) {
      final fuera = v != null && (v < lo || v > hi);
      return Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(nombre),
          FittedBox(
            child: Text(v == null ? '--' : '${v.toStringAsFixed(1)} $u',
                style: (fuera ? Tono.alerta : TextStyle(fontWeight: FontWeight.w700, color: Tono.marca)).copyWith(fontSize: 34, height: 1.25)),
          ),
          Text(
            v == null ? 'Sin lecturas' : v > hi ? 'Por arriba de ${hi.toStringAsFixed(1)} $u' : v < lo ? 'Por debajo de ${lo.toStringAsFixed(1)} $u' : 'En rango',
            style: fuera ? Tono.alerta : fuerte,
          ),
          Text('Permitido: ${lo.toStringAsFixed(1)} a ${hi.toStringAsFixed(1)} $u', style: const TextStyle(fontSize: 13)),
        ]),
      );
    }

    return Seccion(
      titulo: camara,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: [
          dato('Temperatura', l?.temperatura, '°C', p.tMin, p.tMax),
          dato('Humedad relativa', l?.humedad, '%', p.hMin, p.hMax),
        ]),
        const Divider(height: 24),
        Wrap(spacing: 24, runSpacing: 4, children: [
          if (e.api != null)
            Text(
              puerta == null ? 'Puerta cerrada' : 'Puerta abierta hace ${duracion(e.ahora.difference(puerta.abiertaEn))}',
              style: puerta == null ? fuerte : Tono.alerta,
            ),
          if (l != null)
            Text('${vieja ? 'Sin lecturas nuevas desde' : 'Última lectura'} ${fechaHora(l.fecha)}',
                style: vieja ? Tono.alerta : null),
        ]),
      ]),
    );
  }
}
