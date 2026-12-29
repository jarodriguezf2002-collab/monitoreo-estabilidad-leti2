import 'package:flutter/material.dart';

import '../config.dart';
import '../estado.dart';
import '../modelos.dart';
import '../widgets/comunes.dart';

class PantallaAccesos extends StatefulWidget {
  const PantallaAccesos({super.key});
  @override
  State<PantallaAccesos> createState() => _PantallaAccesosState();
}

class _PantallaAccesosState extends State<PantallaAccesos> {
  List<Map<String, dynamic>> _personal = [];
  String? _origen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final e = Ambito.de(context);
    if (e.api != null && _origen != e.origen) _cargarPersonal(e);
  }

  Future<void> _cargarPersonal(EstadoApp e) async {
    final o = _origen = e.origen;
    try {
      final p = await e.api!.lista('/personal', (j) => j, {'origen': o});
      if (mounted && o == _origen) setState(() => _personal = p);
    } catch (_) {
      _origen = null; // se reintenta en la próxima actualización
    }
  }

  Future<void> _registrar(EstadoApp e) async {
    final n = TextEditingController(), c = TextEditingController(), k = TextEditingController();
    final ok = await dialogoFormulario(
      context,
      titulo: 'Registrar persona',
      aceptar: 'Registrar',
      campos: (_) => [
        TextField(controller: n, autofocus: true, decoration: const InputDecoration(labelText: 'Nombre y apellido')),
        TextField(controller: c, decoration: const InputDecoration(labelText: 'Cargo')),
        TextField(
          controller: k,
          decoration: const InputDecoration(labelText: 'Identificador en el lector biométrico', helperText: 'El número que asigna el lector. Aquí no se guarda la huella.'),
        ),
      ],
      alAceptar: () => e.hacer((api) => api.enviar('/personal', {'nombre': n.text, 'cargo': c.text, 'credencial': k.text, 'origen': e.origen})),
    );
    if (ok && mounted) {
      await _cargarPersonal(e);
      if (mounted) avisar(context, 'Persona registrada.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = Ambito.de(context);
    if (e.api == null) {
      return const Pagina(children: [Seccion(titulo: 'Accesos y puertas', child: Text('Los accesos se registran cuando el servidor está publicado.'))]);
    }
    return Pagina(children: [
      Seccion(
        titulo: 'Ahora',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
          Text.rich(TextSpan(children: [
            const TextSpan(text: 'En la antesala: ', style: fuerte),
            TextSpan(text: e.presentes.isEmpty ? 'nadie registrado' : e.presentes),
          ])),
          for (final c in kCamaras)
            () {
              final p = e.puertasAbiertas.where((x) => x.camara == c).firstOrNull;
              return Text.rich(TextSpan(children: [
                TextSpan(text: 'Puerta de $c: ', style: fuerte),
                TextSpan(
                  text: p == null ? 'cerrada' : 'abierta hace ${duracion(e.ahora.difference(p.abiertaEn))}',
                  style: p == null ? null : Tono.alerta,
                ),
              ]));
            }(),
        ]),
      ),
      Seccion(
        titulo: 'Aperturas de puerta (sensor magnético)',
        child: Tabla(
          vacia: 'No hay aperturas en este período.',
          columnas: const ['Abierta', 'Cámara', 'Cerrada', 'Duración', 'Personas en la antesala'],
          filas: [
            for (final p in e.puertas.take(50))
              [
                Text(fechaHora(p.abiertaEn), style: cifras),
                Text(p.camara),
                Text(p.cerradaEn == null ? 'Sigue abierta' : fechaHora(p.cerradaEn!),
                    style: p.cerradaEn == null ? Tono.alerta : cifras),
                Text(duracion((p.cerradaEn ?? e.ahora).difference(p.abiertaEn))),
                Text(p.presentes.isEmpty ? 'Nadie registrado' : p.presentes),
              ],
          ],
        ),
      ),
      Seccion(
        titulo: 'Entradas y salidas (lector biométrico)',
        child: Tabla(
          vacia: 'No hay accesos en este período.',
          columnas: const ['Fecha y hora', 'Persona', 'Evento'],
          filas: [
            for (final a in e.accesos.take(50))
              [
                Text(fechaHora(a.fecha), style: cifras),
                Text(a.nombre),
                Text(a.etiqueta, style: a.tipo == 'denegado' ? Tono.alerta : null),
              ],
          ],
        ),
      ),
      Seccion(
        titulo: 'Personal autorizado',
        accion: e.usuario!.puedeConfigurar ? OutlinedButton(onPressed: () => _registrar(e), child: const Text('Registrar persona')) : null,
        child: Tabla(
          vacia: 'No hay personas registradas para este origen de datos.',
          columnas: const ['Nombre', 'Cargo', 'Identificador en el lector'],
          filas: [for (final p in _personal) [Text('${p['nombre']}'), Text('${p['cargo'] ?? ''}'), Text('${p['credencial']}')]],
        ),
      ),
    ]);
  }
}
