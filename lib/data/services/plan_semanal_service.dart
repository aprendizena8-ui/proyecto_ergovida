import '../models/plan_semanal_model.dart';
import 'api_client.dart';

class PlanSemanalService {
  Future<PlanDia> miMetaHoy() async {
    try {
      final data = await ApiClient.get('/plan-semanal/mi-dia');
      if (data is Map<String, dynamic>) return PlanDia.fromJson(data);
      if (data is Map) return PlanDia.fromJson(Map<String, dynamic>.from(data));
    } catch (_) {}
    final hoy = DateTime.now();
    return PlanDia.vacio(
      '${hoy.year}-${hoy.month.toString().padLeft(2, '0')}-${hoy.day.toString().padLeft(2, '0')}',
      hoy.weekday,
    );
  }

  Future<List<PlanDia>> miSemana() async {
    try {
      final data = await ApiClient.get('/plan-semanal/mi-semana');
      if (data is List) {
        return data.whereType<Map>().map((e) => PlanDia.fromJson(Map<String, dynamic>.from(e))).toList();
      }
    } catch (_) {}
    return const [];
  }

  /// Solo líder SST.
  Future<List<PlanDia>> semanaUsuario(int usuarioId) async {
    try {
      final data = await ApiClient.get('/plan-semanal/usuario?usuarioId=$usuarioId');
      if (data is List) {
        return data.whereType<Map>().map((e) => PlanDia.fromJson(Map<String, dynamic>.from(e))).toList();
      }
    } catch (_) {}
    return const [];
  }

  /// Obtiene el plan para el editor (FIJO por defecto, o SEMANAL por fecha).
  Future<PlanSemanal> obtener({DateTime? fecha}) async {
    try {
      final query = fecha == null
          ? ''
          : '?fecha=${fecha.year}-${fecha.month.toString().padLeft(2, '0')}-${fecha.day.toString().padLeft(2, '0')}';
      final data = await ApiClient.get('/plan-semanal$query');
      if (data is Map<String, dynamic>) return PlanSemanal.fromJson(data);
      if (data is Map) return PlanSemanal.fromJson(Map<String, dynamic>.from(data));
    } catch (_) {}
    return const PlanSemanal(planId: null, modo: null, semanaInicio: null, vigenteDesde: null, dias: []);
  }

  /// Guarda plan. [dias] mapa diaSemana -> lista de ejercicios (con hora).
  Future<PlanSemanal> guardar({
    required String modo,
    DateTime? semanaInicio,
    required Map<int, List<EjercicioPlanSemanal>> dias,
  }) async {
    final body = <String, dynamic>{
      'modo': modo,
      if (semanaInicio != null)
        'semanaInicio':
            '${semanaInicio.year}-${semanaInicio.month.toString().padLeft(2, '0')}-${semanaInicio.day.toString().padLeft(2, '0')}',
      'dias': [
        for (var dia = 1; dia <= 7; dia++)
          {
            'diaSemana': dia,
            'ejercicios': (dias[dia] ?? const [])
                .map((e) => e.toJson())
                .toList(),
          },
      ],
    };
    final data = await ApiClient.post('/plan-semanal', body);
    if (data is Map<String, dynamic>) return PlanSemanal.fromJson(data);
    if (data is Map) return PlanSemanal.fromJson(Map<String, dynamic>.from(data));
    return const PlanSemanal(planId: null, modo: null, semanaInicio: null, vigenteDesde: null, dias: []);
  }
}