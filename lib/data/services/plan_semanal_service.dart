import '../models/plan_semanal_model.dart';
import 'api_client.dart';

/// Acceso al planificador semanal global.
///
/// La app nunca escribe directamente en Supabase: todo pasa por el backend,
/// que valida el rol Líder SST y las reglas de conteo.
class PlanSemanalService {
  String? ultimoError;

  String _fecha(DateTime fecha) {
    final mes = fecha.month.toString().padLeft(2, '0');
    final dia = fecha.day.toString().padLeft(2, '0');
    return '${fecha.year}-$mes-$dia';
  }

  String _detalleError(Object error) {
    final texto = error.toString().replaceAll('Exception: ', '').trim();
    return texto.isEmpty ? 'No se pudo conectar con el backend.' : texto;
  }

  Future<PlanDia> obtenerPlanDia({
    DateTime? fecha,
    int? usuarioId,
  }) async {
    final consulta = fecha == null ? '' : '?fecha=${_fecha(fecha)}';
    final endpoint = usuarioId == null
        ? '/plan-semanal/actual$consulta'
        : '/plan-semanal/usuario/$usuarioId$consulta';
    try {
      final data = await ApiClient.get(endpoint);
      ultimoError = null;
      if (data is Map) {
        return PlanDia.fromJson(Map<String, dynamic>.from(data));
      }
      return PlanDia.vacio();
    } catch (error) {
      ultimoError = _detalleError(error);
      return PlanDia.vacio();
    }
  }

  Future<PlanSemanalEditor> obtenerPlanParaEditar({DateTime? fecha}) async {
    final consulta = fecha == null ? '' : '?fecha=${_fecha(fecha)}';
    try {
      final data = await ApiClient.get('/plan-semanal/editor$consulta');
      ultimoError = null;
      if (data is Map) {
        return PlanSemanalEditor.fromJson(Map<String, dynamic>.from(data));
      }
      return PlanSemanalEditor.vacio();
    } catch (error) {
      ultimoError = _detalleError(error);
      return PlanSemanalEditor.vacio();
    }
  }

  Future<PlanSemanalEditor?> guardarPlan({
    required String modo,
    DateTime? semanaInicio,
    required Map<int, List<EjercicioPlanSemanal>> dias,
  }) async {
    final cuerpo = <String, dynamic>{
      'modo': modo,
      if (modo == 'SEMANAL' && semanaInicio != null)
        'semanaInicio': _fecha(semanaInicio),
      'dias': List.generate(7, (indice) {
        final dia = indice + 1;
        final ejercicios = dias[dia] ?? const <EjercicioPlanSemanal>[];
        return {
          'diaSemana': dia,
          'ejercicios': ejercicios.map((item) => item.toJson()).toList(),
        };
      }),
    };

    try {
      final data = await ApiClient.post('/plan-semanal', cuerpo);
      ultimoError = null;
      if (data is Map) {
        return PlanSemanalEditor.fromJson(Map<String, dynamic>.from(data));
      }
      return null;
    } catch (error) {
      ultimoError = _detalleError(error);
      return null;
    }
  }
}
