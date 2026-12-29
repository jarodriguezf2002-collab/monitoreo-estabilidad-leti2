import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'web_util.dart';

/// Inicio de sesión con Microsoft Entra (OAuth 2.0 con PKCE), con el registro que ya usaba la aplicación.
abstract final class SesionMicrosoft {
  static const clientId = '6e29c539-1074-4a31-a206-7fa7d7fdb9bf';
  static const tenantId = '2f5a4c2b-1ce8-4b06-8a5c-7a77d7b80c9c';
  static const _alcance = 'openid profile email User.Read';
  static const _kVerificador = 'leti_pkce_verifier', _kEstado = 'leti_oauth_state';

  static String _aleatorio(int n) {
    const c = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final r = Random.secure();
    return List.generate(n, (_) => c[r.nextInt(c.length)]).join();
  }

  static Future<void> iniciar() async {
    final verificador = _aleatorio(64), estado = _aleatorio(24);
    guardarSesion(_kVerificador, verificador);
    guardarSesion(_kEstado, estado);
    await launchUrl(
      Uri.https('login.microsoftonline.com', '/$tenantId/oauth2/v2.0/authorize', {
        'client_id': clientId,
        'response_type': 'code',
        'redirect_uri': direccionPagina,
        'response_mode': 'query',
        'scope': _alcance,
        'state': estado,
        'code_challenge': base64Url.encode(sha256.convert(utf8.encode(verificador)).bytes).replaceAll('=', ''),
        'code_challenge_method': 'S256',
        'prompt': 'select_account',
      }),
      webOnlyWindowName: '_self',
    );
  }

  /// Si la página viene de Microsoft, canjea el código y devuelve el `id_token`.
  static Future<String?> procesarRetorno() async {
    final p = Uri.base.queryParameters;
    if (p['error'] != null) {
      limpiarParametrosUrl();
      throw Exception('Microsoft rechazó el ingreso: ${p['error_description'] ?? p['error']}');
    }
    final codigo = p['code'];
    if (codigo == null || codigo.isEmpty) return null;
    final estado = leerSesion(_kEstado), verificador = leerSesion(_kVerificador);
    limpiarParametrosUrl();
    guardarSesion(_kEstado, null);
    guardarSesion(_kVerificador, null);
    if (estado == null || estado != p['state'] || verificador == null) {
      throw Exception('El ingreso no se pudo verificar. Intenta de nuevo.');
    }
    final r = await http.post(
      Uri.parse('https://login.microsoftonline.com/$tenantId/oauth2/v2.0/token'),
      body: {
        'client_id': clientId,
        'grant_type': 'authorization_code',
        'code': codigo,
        'redirect_uri': direccionPagina,
        'code_verifier': verificador,
        'scope': _alcance,
      },
    );
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    final token = j['id_token'];
    if (r.statusCode != 200 || token is! String) {
      throw Exception('Microsoft no entregó la sesión (${r.statusCode}): ${j['error_description'] ?? 'sin detalle'}');
    }
    return token;
  }

  /// Datos del `id_token`, solo para mostrar el nombre. Quien valida la firma es el servidor.
  static Map<String, dynamic> datos(String idToken) =>
      jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(idToken.split('.')[1])))) as Map<String, dynamic>;
}
