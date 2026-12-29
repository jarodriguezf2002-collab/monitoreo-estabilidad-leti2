import 'package:flutter/material.dart';

import '../config.dart';
import '../estado.dart';
import '../sesion_microsoft.dart';
import '../widgets/comunes.dart';

class PantallaIngreso extends StatelessWidget {
  const PantallaIngreso({super.key});

  @override
  Widget build(BuildContext context) {
    final e = Ambito.de(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Center(child: Logo(84)),
                  const SizedBox(height: 24),
                  Text('Monitoreo de Estabilidad',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Tono.marca)),
                  const SizedBox(height: 6),
                  const Text('Temperatura, humedad y accesos de las cámaras Natural y Acelerada', textAlign: TextAlign.center),
                  const SizedBox(height: 28),
                  if (e.iniciando)
                    const Center(child: CircularProgressIndicator())
                  else ...[
                    FilledButton(onPressed: SesionMicrosoft.iniciar, child: const Text('Ingresar con Microsoft')),
                    if (e.demo) ...[
                      const SizedBox(height: 24),
                      const Divider(),
                      const SizedBox(height: 16),
                      const Text('Demostración en este equipo. Elige con qué rol entrar:', style: fuerte),
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final r in Usuario.nombresRol.entries)
                          OutlinedButton(onPressed: () => e.ingresarDemo(r.key), child: Text(r.value)),
                      ]),
                    ],
                  ],
                  if (e.errorIngreso != null) ...[
                    const SizedBox(height: 16),
                    Text(e.errorIngreso!, style: Tono.alerta),
                  ],
                  const SizedBox(height: 12),
                  const Center(child: BotonTema()),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
