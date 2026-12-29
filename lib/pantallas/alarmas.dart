import 'package:flutter/material.dart';

import '../config.dart';
import '../estado.dart';
import '../modelos.dart';
import '../widgets/comunes.dart';

class PantallaAlarmas extends StatelessWidget {
  const PantallaAlarmas({super.key});

  @override
  Widget build(BuildContext context) {
    final e = Ambito.de(context);
    if (e.api == null) {
      return const Pagina(children: [Seccion(titulo: 'Alarmas', child: Text('Las alarmas se registran cuando el servidor está publicado.'))]);
    }
    final cerradas = e.alarmas.where((a) => a.resueltaEn != null).toList();
    return Pagina(children: [
      for (final a in e.avisos) Aviso(a),
      Seccion(
        titulo: 'Alarmas abiertas',
        child: e.activas.isEmpty
            ? const Text('No hay alarmas abiertas.')
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [for (final a in e.activas) _Abierta(a, key: ValueKey(a.id))]),
      ),
      Seccion(
        titulo: 'Historial de alarmas cerradas',
        child: Tabla(
          vacia: 'Aún no se ha cerrado ninguna alarma en este período.',
          columnas: const ['Inicio', 'Cámara', 'Condición', 'Extremo', 'Nivel', 'Causa probable', 'Cerrada por', 'Observación'],
          filas: [
            for (final a in cerradas)
              [
                Text(fechaHora(a.abiertaEn), style: cifras),
                Text(a.camara),
                Text('${a.nombreVariable} ${a.sentido.toLowerCase()}'),
                Text('${a.valorExtremo.toStringAsFixed(1)} ${a.unidad}'),
                Text('${a.nivel}'),
                _largo(a.causa),
                Text('${a.resueltaPor}\n${fechaHora(a.resueltaEn!)}'),
                _largo(a.observacion ?? ''),
              ],
          ],
        ),
      ),
    ]);
  }
}

Widget _largo(String t) => SizedBox(width: 280, child: Tooltip(message: t, child: Text(t, maxLines: 3, overflow: TextOverflow.ellipsis)));

class _Abierta extends StatelessWidget {
  final Alarma a;
  const _Abierta(this.a, {super.key});

  @override
  Widget build(BuildContext context) {
    final e = Ambito.de(context), falta = e.faltaPara(a), fuera = a.normalizadaEn == null;
    final color = fuera ? Paleta.rojo : Tono.marca;
    Widget linea(String k, String v) => Text.rich(TextSpan(children: [TextSpan(text: '$k: ', style: fuerte), TextSpan(text: v)]));
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(border: Border.all(color: color, width: 1.5), borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
          Icon(a.porArriba ? Icons.arrow_upward : Icons.arrow_downward, color: Tono.oscuro ? Paleta.blanco : color, size: 26),
          Expanded(
            child: Text('${a.camara}: ${a.nombreVariable.toLowerCase()} ${a.sentido.toLowerCase()} del parámetro',
                style: fuera ? Tono.alerta.copyWith(fontSize: 17) : tituloSeccion),
          ),
        ]),
        linea('Límite', '${a.limite.toStringAsFixed(1)} ${a.unidad}. Se disparó con ${a.valorInicial.toStringAsFixed(1)} ${a.unidad} y llegó a ${a.valorExtremo.toStringAsFixed(1)} ${a.unidad}'),
        linea('Inicio', '${fechaHora(a.abiertaEn)} (hace ${duracion(e.ahora.difference(a.abiertaEn))})'),
        if (a.causa.isNotEmpty) linea('Causa probable', a.causa),
        linea(
          'Estado',
          a.normalizadaEn != null
              ? 'Volvió al rango el ${fechaHora(a.normalizadaEn!)}. Falta la observación para cerrarla.'
              : a.atendidaEn != null
                  ? 'La atiende ${a.atendidaPor} desde ${fechaHora(a.atendidaEn!)}. Se podrá cerrar cuando vuelva al rango.'
                  : 'Sin atender. Nivel ${a.nivel}: ${a.grupos}.${falta == null ? ' Es el último nivel.' : ' Si nadie la atiende, sube de nivel en ${duracion(falta)}.'}',
        ),
        if (a.notificaciones.isNotEmpty)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Tono.tarjeta),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero, childrenPadding: const EdgeInsets.only(bottom: 8), dense: true,
              expandedCrossAxisAlignment: CrossAxisAlignment.start, expandedAlignment: Alignment.centerLeft,
              title: Text('Avisos a los grupos (${a.notificaciones.length})', style: fuerte),
              children: [
                for (final n in a.notificaciones)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      '${fechaHora(n.fecha)}   ${n.tipo == 'normalizada' ? 'Normalización' : 'Nivel ${n.nivel}'}: ${n.detalle.isEmpty ? n.estado : n.detalle}',
                      style: n.estado == 'error' ? Tono.alerta : null,
                    ),
                  ),
              ],
            ),
          ),
        if (e.usuario!.puedeOperar)
          Wrap(spacing: 10, runSpacing: 8, children: [
            if (a.escalando) FilledButton(onPressed: () => atenderAlarma(context, e, a), child: const Text('Atender')),
            if (!fuera) FilledButton(onPressed: () => cerrarAlarma(context, e, a), child: const Text('Registrar observación y cerrar')),
          ]),
      ]),
    );
  }
}
