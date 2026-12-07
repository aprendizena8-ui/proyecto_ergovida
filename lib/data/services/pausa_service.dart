import '../../core/constants/activity_types.dart';
import 'api_client.dart';

class ResultadoRegistroPausa {
  final bool ok;
  final bool cuentaSst;
  final bool practicaLibre;
  const ResultadoRegistroPausa({required this.ok, required this.cuentaSst, required this.practicaLibre});
  const ResultadoRegistroPausa.error() : ok = false, cuentaSst = false, practicaLibre = false;
}

class PausaService {
  // GET: Todas las pausas
  Future<List<dynamic>> obtenerTodas() async {
    try {
      final data = await ApiClient.get('/pausas-realizadas');
      return data as List<dynamic>;
    } catch (e) {
      print('Error al obtener pausas: $e');
      return [];
    }
  }

  // GET: Pausas por usuario
  Future<List<dynamic>> obtenerPorUsuario(int usuarioId) async {
    try {
      final data = await ApiClient.get('/pausas-realizadas/usuario/$usuarioId');
      return data as List<dynamic>;
    } catch (e) {
      print('Error al obtener pausas del usuario: $e');
      return [];
    }
  }

  // POST: Registrar pausa
  Future<ResultadoRegistroPausa> registrarPausa({
    required int usuarioId,
    int? ejercicioId,
    required bool completada,
    String tipo = ActivityTypes.detectedExercise,
  }) async {
    try {
      final data = await ApiClient.post('/pausas-realizadas', {
        'usuarioId': usuarioId,
        // Las rutinas no tienen ejercicio de catálogo; el backend normaliza 0.
        'ejercicioId': ejercicioId ?? 0,
        'completada': completada,
        'tipo': ActivityTypes.normalize(tipo),
      });
      final map = data is Map ? Map<String, dynamic>.from(data) : const <String, dynamic>{};
      final cuentaSst = map['cuentaSst'] == true;
      final esDetectado = ActivityTypes.normalize(tipo) == ActivityTypes.detectedExercise;
      return ResultadoRegistroPausa(
        ok: true,
        cuentaSst: cuentaSst,
        practicaLibre: completada && esDetectado && !cuentaSst,
      );
    } catch (e) {
      print('Error al registrar pausa: $e');
      return const ResultadoRegistroPausa.error();
    }
  }
}
