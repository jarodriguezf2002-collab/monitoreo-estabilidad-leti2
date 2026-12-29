import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import 'config.dart';
import 'estado.dart';
import 'pantallas/ingreso.dart';
import 'pantallas/marco.dart';
import 'push_notifications.dart';
import 'web_util.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SemanticsBinding.instance.ensureSemantics(); // lectores de pantalla
  await initPushNotifications();
  Tono.oscuro = leerPreferencia(kClaveTema) == 'oscuro';
  runApp(Ambito(estado: EstadoApp()..iniciar(), child: const AplicacionEstabilidad()));
}

class AplicacionEstabilidad extends StatelessWidget {
  const AplicacionEstabilidad({super.key});

  @override
  Widget build(BuildContext context) {
    final dentro = Ambito.de(context).usuario != null;
    return MaterialApp(
      title: 'Monitoreo de Estabilidad - Grupo Leti',
      debugShowCheckedModeBanner: false,
      theme: temaLeti(),
      // La clave descarta los diálogos abiertos al cerrar la sesión.
      key: ValueKey(dentro),
      home: dentro ? const PantallaPrincipal() : const PantallaIngreso(),
    );
  }
}
