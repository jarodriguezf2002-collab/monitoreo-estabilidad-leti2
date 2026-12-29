import 'package:flutter/material.dart';

import '../config.dart';
import '../estado.dart';
import '../modelos.dart';

class Seccion extends StatelessWidget {
  final String titulo;
  final Widget? accion;
  final Widget child;
  const Seccion({super.key, required this.titulo, this.accion, required this.child});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(
              spacing: 16, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
              children: [Text(titulo, style: tituloSeccion), ?accion],
            ),
            const SizedBox(height: 12),
            child,
          ]),
        ),
      );
}

TextStyle get tituloSeccion => TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Tono.marca);
const fuerte = TextStyle(fontWeight: FontWeight.w700);
const cifras = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);

/// Logo de Grupo Leti. En el tema oscuro va sobre una placa blanca para no alterar sus colores.
class Logo extends StatelessWidget {
  final double alto;
  const Logo(this.alto, {super.key});
  @override
  Widget build(BuildContext context) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: alto,
      padding: oscuro ? EdgeInsets.symmetric(horizontal: alto * 0.15, vertical: alto * 0.08) : EdgeInsets.zero,
      decoration: oscuro ? BoxDecoration(color: Paleta.blanco, borderRadius: BorderRadius.circular(6)) : null,
      child: Image.asset('assets/logo_leti.png', semanticLabel: 'Grupo Leti', filterQuality: FilterQuality.medium),
    );
  }
}

class BotonTema extends StatelessWidget {
  const BotonTema({super.key});
  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: Ambito.de(context).alternarTema,
        icon: Icon(Tono.oscuro ? Icons.light_mode : Icons.dark_mode),
        color: Tono.marca,
        tooltip: Tono.oscuro ? 'Usar modo claro' : 'Usar modo oscuro',
      );
}

/// Contenido desplazable de una pantalla, con ancho máximo.
class Pagina extends StatelessWidget {
  final List<Widget> children;
  const Pagina({super.key, required this.children});
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1400),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: children),
          ),
        ),
      );
}

/// Aviso con texto y acción opcional. `rojo` se reserva para lo que exige atención.
class Aviso extends StatelessWidget {
  final String texto;
  final bool rojo;
  final List<Widget> acciones;
  const Aviso(this.texto, {super.key, this.rojo = false, this.acciones = const []});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: rojo ? Paleta.rojo : Theme.of(context).colorScheme.surface,
          border: Border.all(color: rojo ? Paleta.rojo : Tono.marca),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 8,
          children: [
            Text(texto, style: TextStyle(color: rojo ? Paleta.blanco : Tono.marca, fontWeight: FontWeight.w600)),
            if (acciones.isNotEmpty) Wrap(spacing: 8, children: acciones),
          ],
        ),
      );
}

/// Tabla con cabecera azul que se desplaza de lado en pantallas estrechas.
class Tabla extends StatelessWidget {
  final List<String> columnas;
  final List<List<Widget>> filas;
  final String vacia;
  const Tabla({super.key, required this.columnas, required this.filas, required this.vacia});
  @override
  Widget build(BuildContext context) {
    if (filas.isEmpty) return Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(vacia));
    return LayoutBuilder(
      builder: (_, c) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: c.maxWidth),
          child: DataTable(
            headingRowColor: const WidgetStatePropertyAll(Paleta.azul),
            headingTextStyle: const TextStyle(color: Paleta.blanco, fontWeight: FontWeight.w700),
            headingRowHeight: 40, dataRowMinHeight: 38, dataRowMaxHeight: double.infinity, columnSpacing: 24, horizontalMargin: 12,
            columns: [for (final t in columnas) DataColumn(label: Text(t))],
            rows: [for (final f in filas) DataRow(cells: [for (final w in f) DataCell(Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: w))])],
          ),
        ),
      ),
    );
  }
}

void avisar(BuildContext c, String texto, {bool error = false}) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(texto, style: const TextStyle(color: Paleta.blanco)), backgroundColor: error ? Paleta.rojo : Paleta.azul));

/// Diálogo con campos. `alAceptar` devuelve un mensaje de error para dejarlo abierto, o nulo para cerrarlo.
Future<bool> dialogoFormulario(BuildContext context, {
  required String titulo, required String aceptar, required List<Widget> Function(StateSetter) campos, required Future<String?> Function() alAceptar,
}) async {
  String? error;
  var enviando = false;
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, cambiar) => AlertDialog(
            title: Text(titulo, style: tituloSeccion),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
                  const SizedBox(height: 2),
                  ...campos(cambiar),
                  if (error != null) Text(error!, style: Tono.alerta),
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: enviando ? null : () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
              FilledButton(
                onPressed: enviando
                    ? null
                    : () async {
                        cambiar(() => enviando = true);
                        final e = await alAceptar();
                        if (!ctx.mounted) return;
                        if (e == null) return Navigator.pop(ctx, true);
                        cambiar(() {
                          error = e;
                          enviando = false;
                        });
                      },
                child: Text(aceptar),
              ),
            ],
          ),
        ),
      ) ??
      false;
}

Future<void> atenderAlarma(BuildContext context, EstadoApp e, Alarma a) async {
  final error = await e.hacer((api) => api.enviar('/alarmas/${a.id}/atender'));
  if (context.mounted) avisar(context, error ?? 'Quedaste a cargo de la alarma. El escalamiento se detuvo.', error: error != null);
}

Future<void> cerrarAlarma(BuildContext context, EstadoApp e, Alarma a) async {
  final obs = TextEditingController();
  final ok = await dialogoFormulario(
    context,
    titulo: 'Cerrar alarma',
    aceptar: 'Guardar y cerrar',
    campos: (_) => [
      Text('${a.camara}: ${a.nombreVariable.toLowerCase()} ${a.sentido.toLowerCase()} del parámetro.\n'
          'Valor extremo ${a.valorExtremo.toStringAsFixed(1)} ${a.unidad} (límite ${a.limite.toStringAsFixed(1)} ${a.unidad}).'),
      if (a.causa.isNotEmpty) Text('Causa probable: ${a.causa}'),
      TextField(
        controller: obs, autofocus: true, minLines: 4, maxLines: 8, maxLength: 2000,
        decoration: const InputDecoration(labelText: 'Observación: qué sucedió y qué se hizo', alignLabelWithHint: true),
      ),
    ],
    alAceptar: () async => obs.text.trim().length < 10
        ? 'Escribe una observación de al menos 10 caracteres.'
        : e.hacer((api) => api.enviar('/alarmas/${a.id}/resolver', {'observacion': obs.text})),
  );
  if (ok && context.mounted) avisar(context, 'Alarma cerrada. La observación quedó registrada.');
}
