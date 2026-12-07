import 'dart:convert';
import 'dart:io';

class AlumnosApi {
  static const baseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://10.0.2.2:3000',
  );

  Future<dynamic> _solicitar(
    String metodo,
    String ruta, [
    Map<String, dynamic>? datos,
  ]) async {
    final cliente = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final solicitud = await cliente.openUrl(
        metodo,
        Uri.parse('$baseUrl$ruta'),
      );
      solicitud.headers.contentType = ContentType.json;
      if (datos != null) solicitud.write(jsonEncode(datos));
      final respuesta = await solicitud.close().timeout(
        const Duration(seconds: 8),
      );
      final cuerpo = await utf8.decoder.bind(respuesta).join();
      if (respuesta.statusCode < 200 || respuesta.statusCode >= 300) {
        throw HttpException('Error de la API: ${respuesta.statusCode}');
      }
      return cuerpo.isEmpty ? null : jsonDecode(cuerpo);
    } finally {
      cliente.close(force: true);
    }
  }

  Future<List<Map<String, dynamic>>> listar() async {
    final datos = await _solicitar('GET', '/alumnos') as List;
    return datos.map((a) => Map<String, dynamic>.from(a as Map)).toList();
  }

  Future<void> insertar(Map<String, dynamic> alumno) async {
    await _solicitar('POST', '/alumnos', alumno);
  }

  Future<void> actualizar(Map<String, dynamic> alumno) async {
    await _solicitar(
      'PUT',
      '/alumnos/${Uri.encodeComponent(alumno['id'] as String)}',
      alumno,
    );
  }

  Future<void> eliminar(String id) async {
    await _solicitar('DELETE', '/alumnos/${Uri.encodeComponent(id)}');
  }
}
