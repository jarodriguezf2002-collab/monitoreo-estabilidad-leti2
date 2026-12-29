import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'web_util.dart';

class ErrorApi implements Exception {
  final int estado;
  final String mensaje;
  const ErrorApi(this.estado, this.mensaje);
  @override
  String toString() => mensaje;
}

/// Dirección de la API según dónde esté publicada la aplicación.
String get direccionApi => kApiUrl.isNotEmpty
    ? kApiUrl
    : servidorWeb.endsWith('github.io')
        ? kApiSupabase
        : '/api';

class Api {
  final String url;
  String token;
  Api(this.url, [this.token = '']);

  Uri _uri(String ruta, Map<String, String?> p) {
    final q = {for (final e in p.entries) if (e.value != null) e.key: e.value!};
    return Uri.base.resolve(url + ruta).replace(queryParameters: q.isEmpty ? null : q);
  }

  Future<dynamic> _pedir(Future<http.Response> Function(Map<String, String>) f) async {
    final http.Response r;
    try {
      r = await f({'Authorization': 'Bearer $token', 'Content-Type': 'application/json'}).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw const ErrorApi(0, 'No hay conexión con el servidor');
    }
    dynamic j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {
      throw ErrorApi(r.statusCode == 200 ? 0 : r.statusCode, 'El servidor no respondió como se esperaba (${r.statusCode})');
    }
    if (r.statusCode != 200) throw ErrorApi(r.statusCode, j is Map ? '${j['error'] ?? 'Error ${r.statusCode}'}' : 'Error ${r.statusCode}');
    return j;
  }

  Future<dynamic> leer(String ruta, [Map<String, String?> p = const {}]) => _pedir((h) => http.get(_uri(ruta, p), headers: h));
  Future<dynamic> enviar(String ruta, [Object cuerpo = const {}]) =>
      _pedir((h) => http.post(_uri(ruta, const {}), headers: h, body: jsonEncode(cuerpo)));
  Future<dynamic> guardar(String ruta, Object cuerpo) => _pedir((h) => http.put(_uri(ruta, const {}), headers: h, body: jsonEncode(cuerpo)));

  Future<List<T>> lista<T>(String ruta, T Function(Map<String, dynamic>) f, [Map<String, String?> p = const {}]) async =>
      [for (final x in await leer(ruta, p) as List) f(x as Map<String, dynamic>)];
}

/// Respaldo de solo lectura mientras la API no esté publicada (RNF-02).
Future<List<Map<String, dynamic>>> leerMedicionesPublicas() async {
  final r = await http.get(
    Uri.parse('$kSupabaseUrl/rest/v1/mediciones_dashboard?select=*&order=fecha.desc'),
    headers: {'apikey': kSupabaseKey, 'Authorization': 'Bearer $kSupabaseKey'},
  );
  if (r.statusCode != 200) throw ErrorApi(r.statusCode, 'Supabase respondió ${r.statusCode}');
  return (jsonDecode(utf8.decode(r.bodyBytes)) as List).cast<Map<String, dynamic>>();
}
