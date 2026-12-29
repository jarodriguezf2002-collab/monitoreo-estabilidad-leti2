import 'package:flutter/material.dart';

import '../config.dart';
import '../estado.dart';
import '../modelos.dart';
import '../widgets/comunes.dart';
import 'accesos.dart';
import 'alarmas.dart';
import 'panel.dart';
import 'parametros.dart';
import 'simulacion.dart';

/// Estructura común: cabecera con el logo, navegación, avisos y la pantalla elegida.
class PantallaPrincipal extends StatefulWidget {
  const PantallaPrincipal({super.key});
  @override
  State<PantallaPrincipal> createState() => _PantallaPrincipalState();
}

class _PantallaPrincipalState extends State<PantallaPrincipal> {
  int _i = 0;

  static const _secciones = [
    (Icons.dashboard_outlined, 'Panel'),
    (Icons.view_in_ar_outlined, 'Simulación 3D'),
    (Icons.notifications_outlined, 'Alarmas'),
    (Icons.sensor_door_outlined, 'Accesos'),
    (Icons.tune, 'Parámetros'),
  ];

  void _ir(int i) {
    final e = Ambito.de(context);
    // La simulación escribe con origen "simulación": se muestran esos datos en el resto de la aplicación.
    if (i == 1 && e.api != null) e.elegirOrigen(kSimulacion);
    if (i != 1) e.marco.ocultar();
    setState(() => _i = i);
  }

  @override
  Widget build(BuildContext context) {
    final e = Ambito.de(context), ancho = MediaQuery.sizeOf(context).width >= 900;
    final pendientes = e.activas.where((a) => a.normalizadaEn == null).toList();
    Widget icono(int i) => i == 2 ? Badge(isLabelVisible: e.activas.isNotEmpty, label: Text('${e.activas.length}'), child: Icon(_secciones[i].$1)) : Icon(_secciones[i].$1);

    final contenido = Column(children: [
      if (!e.conectado) const _Franja(child: Aviso('Sin conexión con el servidor. Los datos en pantalla pueden no estar al día.', rojo: true)),
      if (e.api == null)
        const _Franja(child: Aviso('Modo de solo lectura: el servidor de alarmas aún no está publicado. Se muestran las mediciones ya registradas.')),
      if (e.esSimulacion)
        _Franja(
          child: Aviso(
            e.alarmasPlanta > 0
                ? 'Estás viendo la simulación, pero hay ${e.alarmasPlanta} alarma${e.alarmasPlanta == 1 ? '' : 's'} sin atender en planta.'
                : 'Estás viendo datos de la simulación 3D, no de planta.',
            rojo: e.alarmasPlanta > 0,
            acciones: [
              if (_i != 1)
                TextButton(
                  onPressed: () => e.elegirOrigen(kSensor),
                  style: TextButton.styleFrom(foregroundColor: e.alarmasPlanta > 0 ? Paleta.blanco : Tono.marca),
                  child: const Text('Ver datos de planta'),
                ),
            ],
          ),
        ),
      // En la pantalla de alarmas y en la simulación ya se ven; aquí se avisa en las demás.
      if (_i != 2 && _i != 1)
        for (final a in pendientes.take(2)) _Franja(child: AvisoAlarma(a, alVer: () => _ir(2))),
      Expanded(
        child: switch (_i) {
          0 => const PantallaPanel(),
          1 => const PantallaSimulacion(),
          2 => const PantallaAlarmas(),
          3 => const PantallaAccesos(),
          _ => const PantallaParametros(),
        },
      ),
    ]);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Tono.tarjeta,
        surfaceTintColor: Tono.tarjeta,
        shape: const Border(bottom: BorderSide(color: Paleta.azul, width: 3)),
        toolbarHeight: 64,
        titleSpacing: 16,
        title: Row(children: [
          Flexible(child: Logo(ancho ? 40 : 28)),
          if (ancho) ...[
            const SizedBox(width: 20),
            Flexible(
              child: Text('Monitoreo de Estabilidad',
                  overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: Tono.marca)),
            ),
          ],
        ]),
        actions: [
          if (e.api != null)
            SegmentedButton<String>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: Paleta.azul, selectedForegroundColor: Paleta.blanco, foregroundColor: Tono.marca,
                side: BorderSide(color: Tono.marca), visualDensity: VisualDensity.compact,
                textStyle: TextStyle(fontSize: ancho ? 14 : 12), padding: EdgeInsets.symmetric(horizontal: ancho ? 16 : 8),
              ),
              segments: const [ButtonSegment(value: kSensor, label: Text('Planta')), ButtonSegment(value: kSimulacion, label: Text('Simulación'))],
              selected: {e.origen},
              onSelectionChanged: (s) {
                e.elegirOrigen(s.first);
                if (s.first == kSensor && _i == 1) _ir(0);
              },
            ),
          SizedBox(width: ancho ? 12 : 0),
          if (ancho)
            Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(e.usuario!.nombre, style: TextStyle(fontWeight: FontWeight.w700, color: Tono.marca)),
              Text(e.usuario!.nombreRol, style: const TextStyle(fontSize: 12)),
            ]),
          const BotonTema(),
          IconButton(onPressed: e.salir, icon: const Icon(Icons.logout), color: Tono.marca, tooltip: 'Cerrar sesión'),
          const SizedBox(width: 8),
        ],
      ),
      body: ancho
          ? Row(children: [
              NavigationRail(
                selectedIndex: _i, onDestinationSelected: _ir, labelType: NavigationRailLabelType.all,
                backgroundColor: Tono.tarjeta, indicatorColor: Paleta.azul, minWidth: 104, groupAlignment: -0.95,
                selectedIconTheme: const IconThemeData(color: Paleta.blanco),
                selectedLabelTextStyle: TextStyle(color: Tono.marca, fontWeight: FontWeight.w700, fontSize: 13),
                unselectedLabelTextStyle: TextStyle(color: Tono.texto, fontSize: 13),
                destinations: [
                  for (var i = 0; i < _secciones.length; i++)
                    NavigationRailDestination(icon: icono(i), label: Text(_secciones[i].$2), padding: const EdgeInsets.symmetric(vertical: 4)),
                ],
              ),
              Expanded(child: contenido),
            ])
          : contenido,
      bottomNavigationBar: ancho
          ? null
          : NavigationBar(
              selectedIndex: _i, onDestinationSelected: _ir, height: 66, indicatorColor: Tono.oscuro ? Paleta.azul : Paleta.claro,
              labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 11, color: Tono.texto)),
              destinations: [
                for (var i = 0; i < _secciones.length; i++)
                  NavigationDestination(icon: icono(i), label: i == 1 ? '3D' : _secciones[i].$2),
              ],
            ),
    );
  }
}

class _Franja extends StatelessWidget {
  final Widget child;
  const _Franja({required this.child});
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 0), child: child);
}

/// Franja con la alarma vigente, su dirección y a quién se avisó.
class AvisoAlarma extends StatelessWidget {
  final Alarma a;
  final VoidCallback alVer;
  const AvisoAlarma(this.a, {super.key, required this.alVer});
  @override
  Widget build(BuildContext context) {
    final e = Ambito.de(context), falta = e.faltaPara(a);
    final estilo = TextButton.styleFrom(foregroundColor: Paleta.blanco, side: const BorderSide(color: Paleta.blanco));
    return Aviso(
      '${a.origen == kSimulacion ? '[Simulación] ' : ''}${a.camara}: ${a.nombreVariable.toLowerCase()} ${a.sentido.toLowerCase()} del parámetro '
      '(límite ${a.limite.toStringAsFixed(1)} ${a.unidad}). '
      '${a.atendidaEn != null ? 'Atiende ${a.atendidaPor}.' : 'Nivel ${a.nivel}: ${a.grupos}.${falta == null ? '' : ' Escala en ${duracion(falta)}.'}'}',
      rojo: true,
      acciones: [
        if (a.atendidaEn == null && e.usuario!.puedeOperar)
          TextButton(style: estilo, onPressed: () => atenderAlarma(context, e, a), child: const Text('Atender')),
        TextButton(style: estilo, onPressed: alVer, child: const Text('Ver alarma')),
      ],
    );
  }
}
