import 'package:flutter/material.dart';

import '../estado.dart';
import '../modelos.dart';
import '../widgets/comunes.dart';

double? _numero(String t) => double.tryParse(t.trim().replaceAll(',', '.'));
String _corto(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v'.replaceAll('.', ',');

class PantallaParametros extends StatefulWidget {
  const PantallaParametros({super.key});
  @override
  State<PantallaParametros> createState() => _PantallaParametrosState();
}

class _PantallaParametrosState extends State<PantallaParametros> {
  List<Auditoria> _auditoria = [];
  List<Map<String, dynamic>> _usuarios = [];
  bool _pedido = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final e = Ambito.de(context);
    if (!_pedido && e.api != null) {
      _pedido = true;
      _cargar(e);
    }
  }

  Future<void> _cargar(EstadoApp e) async {
    final a = e.api;
    if (a == null) return;
    try {
      final au = await a.lista('/auditoria', Auditoria.fromJson, {'limite': '100'});
      final us = e.usuario!.esAdministrador ? await a.lista('/usuarios', (j) => j) : <Map<String, dynamic>>[];
      if (mounted) {
        setState(() {
          _auditoria = au;
          _usuarios = us;
        });
      }
    } catch (x) {
      if (mounted) avisar(context, 'No se pudo cargar la auditoría: $x', error: true);
    }
  }

  Future<void> _editar(EstadoApp e, Parametro p) async {
    final o = Parametro.originales[p.camara];
    final c = [for (final v in [p.tempNominal, p.tempTol, p.humNominal, p.humTol]) TextEditingController(text: _corto(v))];
    final motivo = TextEditingController();
    Widget campo(int i, String t, String u) => Expanded(
          child: TextField(
            controller: c[i], keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            decoration: InputDecoration(labelText: t, suffixText: u),
          ),
        );
    final ok = await dialogoFormulario(
      context,
      titulo: 'Parámetros de ${p.camara}',
      aceptar: 'Guardar',
      campos: (_) => [
        Row(spacing: 12, children: [campo(0, 'Temperatura', '°C'), campo(1, 'Tolerancia ±', '°C')]),
        Row(spacing: 12, children: [campo(2, 'Humedad', '%'), campo(3, 'Tolerancia ±', '%')]),
        if (o != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {
                for (final (i, v) in [o.tempNominal, o.tempTol, o.humNominal, o.humTol].indexed) {
                  c[i].text = _corto(v);
                }
              },
              child: Text('Usar los originales: ${_corto(o.tempNominal)} ± ${_corto(o.tempTol)} °C y ${_corto(o.humNominal)} ± ${_corto(o.humTol)} %'),
            ),
          ),
        TextField(controller: motivo, decoration: const InputDecoration(labelText: 'Motivo del cambio')),
        const Text('Aplica a las lecturas nuevas. Las anteriores conservan los límites que tenían.'),
      ],
      alAceptar: () async {
        final v = [for (final x in c) _numero(x.text)];
        if (v.contains(null)) return 'Revisa los números.';
        if (v[0] == p.tempNominal && v[1] == p.tempTol && v[2] == p.humNominal && v[3] == p.humTol) return 'No cambiaste ningún valor.';
        if (motivo.text.trim().length < 5) return 'Indica el motivo del cambio.';
        return e.hacer((api) => api.guardar('/parametros/${Uri.encodeComponent(p.camara)}',
            {'temp_nominal': v[0], 'temp_tol': v[1], 'hum_nominal': v[2], 'hum_tol': v[3], 'motivo': motivo.text}));
      },
    );
    if (ok) {
      await _cargar(e);
      if (mounted) avisar(context, 'Parámetros de ${p.camara} actualizados.');
    }
  }

  Future<void> _editarMinutos(EstadoApp e) async {
    final a = TextEditingController(text: _corto(e.minutos)), b = TextEditingController(text: _corto(e.minutosSim));
    final ok = await dialogoFormulario(
      context,
      titulo: 'Tiempo antes de subir de nivel',
      aceptar: 'Guardar',
      campos: (_) => [
        TextField(controller: a, decoration: const InputDecoration(labelText: 'Alarmas de planta', suffixText: 'min')),
        TextField(controller: b, decoration: const InputDecoration(labelText: 'Alarmas de la simulación', suffixText: 'min', helperText: 'Puedes bajarlo, por ejemplo a 0,5, para mostrar el escalamiento.')),
      ],
      alAceptar: () async {
        final x = _numero(a.text), y = _numero(b.text);
        if (x == null || y == null) return 'Revisa los números.';
        return e.hacer((api) => api.guardar('/configuracion', {'minutos_escalamiento': x, 'minutos_escalamiento_sim': y}));
      },
    );
    if (ok) {
      await e.cargarConfiguracion();
      await _cargar(e);
      if (mounted) avisar(context, 'Tiempos de escalamiento actualizados.');
    }
  }

  Future<void> _asignarRol(EstadoApp e, [Map<String, dynamic>? u]) async {
    final correo = TextEditingController(text: '${u?['correo'] ?? ''}');
    var rol = '${u?['rol'] ?? 'tecnico'}';
    final ok = await dialogoFormulario(
      context,
      titulo: 'Asignar rol',
      aceptar: 'Guardar',
      campos: (cambiar) => [
        TextField(controller: correo, readOnly: u != null, decoration: const InputDecoration(labelText: 'Correo de Microsoft')),
        DropdownButtonFormField<String>(
          initialValue: rol,
          decoration: const InputDecoration(labelText: 'Rol'),
          items: [for (final r in Usuario.nombresRol.entries) DropdownMenuItem(value: r.key, child: Text(r.value))],
          onChanged: (v) => cambiar(() => rol = v!),
        ),
      ],
      alAceptar: () => e.hacer((api) => api.guardar('/usuarios', {'correo': correo.text, 'rol': rol})),
    );
    if (ok) {
      await _cargar(e);
      if (mounted) avisar(context, 'Rol asignado.');
    }
  }

  Future<void> _probar(EstadoApp e, String grupo, String nombre) async {
    final ok = await dialogoFormulario(
      context,
      titulo: 'Enviar prueba a $nombre',
      aceptar: 'Enviar prueba',
      campos: (_) => [Text('Llegará un mensaje de prueba al canal de $nombre en Teams.')],
      alAceptar: () => e.hacer((api) => api.enviar('/prueba-notificacion', {'grupo': grupo})),
    );
    if (ok && mounted) avisar(context, 'Prueba enviada a $nombre.');
  }

  @override
  Widget build(BuildContext context) {
    final e = Ambito.de(context), u = e.usuario!, edita = e.api != null && u.puedeConfigurar;
    return Pagina(children: [
      Seccion(
        titulo: 'Condiciones estables por cámara',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Tabla(
            vacia: '',
            columnas: ['Cámara', 'Temperatura', 'Rango', 'Humedad', 'Rango', 'Último cambio', if (edita) ''],
            filas: [
              for (final p in e.parametros.values)
                [
                  Text(p.camara, style: fuerte),
                  Text('${_corto(p.tempNominal)} ± ${_corto(p.tempTol)} °C'),
                  Text('${_corto(p.tMin)} a ${_corto(p.tMax)} °C'),
                  Text('${_corto(p.humNominal)} ± ${_corto(p.humTol)} %'),
                  Text('${_corto(p.hMin)} a ${_corto(p.hMax)} %'),
                  Text(p.actualizadoPor.contains('@') && p.actualizadoEn != null ? '${p.actualizadoPor}\n${fechaHora(p.actualizadoEn!)}' : 'Valores originales'),
                  if (edita) OutlinedButton(onPressed: () => _editar(e, p), child: const Text('Editar')),
                ],
            ],
          ),
          if (e.api != null && !edita)
            const Padding(padding: EdgeInsets.only(top: 12), child: Text('Solo supervisores, jefes y administradores pueden cambiar estos valores.')),
        ]),
      ),
      if (e.api != null) ...[
        Seccion(
          titulo: 'Escalamiento de alarmas',
          accion: edita ? OutlinedButton(onPressed: () => _editarMinutos(e), child: const Text('Cambiar tiempos')) : null,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
            const Text('Al dispararse: Técnicos.'),
            Text('Tras ${_corto(e.minutos)} min sin atender: Técnicos y Supervisores.'),
            Text('Tras ${_corto(e.minutos)} min más: Técnicos, Supervisores y Jefes.'),
            Text('En la simulación cada paso dura ${_corto(e.minutosSim)} min y no se envían mensajes a Teams, salvo que el servidor se configure para hacerlo.'),
            for (final a in e.avisos) Aviso(a),
            if (u.esAdministrador)
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                const Text('Enviar una prueba a:'),
                for (final (g, n) in const [('tecnicos', 'Técnicos'), ('supervisores', 'Supervisores'), ('jefes', 'Jefes')])
                  OutlinedButton(onPressed: () => _probar(e, g, n), child: Text(n)),
              ]),
          ]),
        ),
        if (u.esAdministrador)
          Seccion(
            titulo: 'Usuarios y roles',
            accion: OutlinedButton(onPressed: () => _asignarRol(e), child: const Text('Agregar usuario')),
            child: Tabla(
              vacia: 'Aún no hay usuarios.',
              columnas: const ['Nombre', 'Correo', 'Rol', ''],
              filas: [
                for (final x in _usuarios)
                  [
                    Text('${x['nombre'] ?? ''}'),
                    Text('${x['correo']}'),
                    Text(Usuario.nombresRol[x['rol']] ?? '${x['rol']}'),
                    x['correo'] == u.correo ? const Text('Tú') : TextButton(onPressed: () => _asignarRol(e, x), child: const Text('Cambiar rol')),
                  ],
              ],
            ),
          ),
        Seccion(
          titulo: 'Auditoría de cambios',
          child: Tabla(
            vacia: 'Aún no hay cambios registrados.',
            columnas: const ['Fecha y hora', 'Usuario', 'Acción', 'Sobre', 'Cambio', 'Motivo'],
            filas: [
              for (final a in _auditoria.take(50))
                [
                  Text(fechaHora(a.fecha), style: cifras),
                  Text(a.usuario.replaceFirst(' (', '\n(')),
                  Text(a.accion),
                  Text(a.entidad),
                  SizedBox(width: 250, child: Tooltip(message: a.cambio, child: Text(a.cambio, maxLines: 3, overflow: TextOverflow.ellipsis))),
                  Text(a.motivo),
                ],
            ],
          ),
        ),
      ],
    ]);
  }
}
