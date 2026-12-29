// Único punto de contacto con el navegador.
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

String? leerSesion(String clave) => web.window.sessionStorage.getItem(clave);
void guardarSesion(String clave, String? valor) => valor == null
    ? web.window.sessionStorage.removeItem(clave)
    : web.window.sessionStorage.setItem(clave, valor);

/// Se conserva entre visitas. La simulación lee la misma clave para seguir el tema.
const kClaveTema = 'leti_tema';
String? leerPreferencia(String clave) => web.window.localStorage.getItem(clave);
void guardarPreferencia(String clave, String valor) => web.window.localStorage.setItem(clave, valor);

String get servidorWeb => web.window.location.hostname;

/// Dirección de esta página sin parámetros; es la que se registra en Entra como URI de redirección.
String get direccionPagina {
  final l = web.window.location;
  if (!l.host.contains('github.io')) return '${l.origin}/';
  return '${l.origin}${l.pathname.endsWith('/') ? l.pathname : '${l.pathname}/'}';
}

void limpiarParametrosUrl() => web.window.history.replaceState(null, '', direccionPagina);

void descargar(Uint8List datos, String nombre, String tipo) {
  final blob = web.Blob([datos.toJS].toJS, web.BlobPropertyBag(type: tipo));
  final url = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = nombre;
  web.document.body!.append(a);
  a.click();
  a.remove();
  // Revocar de inmediato cancela la descarga en algunos navegadores.
  Future.delayed(const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));
}

/// Marco de la simulación 3D. Vive fuera del árbol de Flutter para que siga
/// funcionando (y transmitiendo) al cambiar de pestaña.
class MarcoSimulacion {
  web.HTMLIFrameElement? _marco;
  JSFunction? _oyente;
  bool get iniciado => _marco != null;

  void mostrar(double x, double y, double ancho, double alto, void Function() alRecibirEvento) {
    var m = _marco;
    if (m == null) {
      m = _marco = web.HTMLIFrameElement()
        ..src = 'sim3d/index.html'
        ..title = 'Simulación 3D de las cámaras de estabilidad'
        ..allow = 'fullscreen';
      m.style
        ..position = 'fixed'
        ..border = '0'
        ..zIndex = '10';
      web.document.body!.append(m);
      _oyente = ((web.MessageEvent e) {
        if (e.origin == web.window.location.origin && e.source == _marco?.contentWindow) alRecibirEvento();
      }).toJS;
      web.window.addEventListener('message', _oyente);
    }
    m.style
      ..left = '${x}px'
      ..top = '${y}px'
      ..width = '${ancho}px'
      ..height = '${alto}px'
      ..visibility = 'visible';
  }

  void ocultar() => _marco?.style.visibility = 'hidden';

  void cerrar() {
    _marco?.remove();
    _marco = null;
    if (_oyente != null) web.window.removeEventListener('message', _oyente);
    _oyente = null;
  }
}
