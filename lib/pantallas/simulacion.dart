import 'package:flutter/material.dart';

import '../estado.dart';
import '../widgets/comunes.dart';

/// Reserva el espacio donde se coloca el marco de la simulación (web/sim3d).
class PantallaSimulacion extends StatefulWidget {
  const PantallaSimulacion({super.key});
  @override
  State<PantallaSimulacion> createState() => _PantallaSimulacionState();
}

class _PantallaSimulacionState extends State<PantallaSimulacion> {
  final _hueco = GlobalKey();
  late EstadoApp _e;

  void _colocar() {
    if (!mounted || _e.usuario == null) return;
    final caja = _hueco.currentContext?.findRenderObject() as RenderBox?;
    if (caja == null || !caja.hasSize) return;
    final o = caja.localToGlobal(Offset.zero);
    _e.marco.mostrar(o.dx, o.dy, caja.size.width, caja.size.height, () => _e.consultar());
  }

  @override
  void deactivate() {
    _e.marco.ocultar();
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) {
    _e = Ambito.de(context);
    if (_e.api == null) {
      return const Pagina(children: [
        Seccion(
          titulo: 'Simulación 3D',
          child: Text('La simulación registra sus eventos en el servidor de alarmas, que aún no está publicado. '
              'Para probarla en este equipo usa la demostración local descrita en el archivo README.'),
        ),
      ]);
    }
    return LayoutBuilder(builder: (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _colocar());
      return SizedBox.expand(key: _hueco, child: const Center(child: CircularProgressIndicator()));
    });
  }
}
