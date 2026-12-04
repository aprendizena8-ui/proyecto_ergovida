/// Modelos del planificador semanal del Líder SST y de la meta diaria.
///
/// El backend es la fuente de verdad: aquí solo se interpretan las respuestas
/// ya validadas (qué ejercicios aplican hoy y cuántos van realizados).
library;

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

String? _asText(dynamic value) {
  final texto = value?.toString().trim();
  return texto == null || texto.isEmpty ? null : texto;
}

class EjercicioMetaDia {
  final int ejercicioId;
  final String nombre;
  final String? descripcion;
  final int duracion;
  final String? categoria;
  final int cantidad;
  final int realizado;
  final bool cumplido;

  const EjercicioMetaDia({
    required this.ejercicioId,
    required this.nombre,
    required this.descripcion,
    required this.duracion,
    required this.categoria,
    required this.cantidad,
    required this.realizado,
    required this.cumplido,
  });

  factory EjercicioMetaDia.fromJson(Map<String, dynamic> json) {
    return EjercicioMetaDia(
      ejercicioId: _asInt(json['ejercicioId']),
      nombre: _asText(json['nombre']) ?? 'Ejercicio',
      descripcion: _asText(json['descripcion']),
      duracion: _asInt(json['duracion']),
      categoria: _asText(json['categoria']),
      cantidad: _asInt(json['cantidad']),
      realizado: _asInt(json['realizado']),
      cumplido: json['cumplido'] == true,
    );
  }

  String get etiquetaProgreso => '$realizado de $cantidad';
}

class PlanDia {
  final String fecha;
  final int diaSemana;
  final bool hayPlan;
  final int? planId;
  final String? modo;
  final String? semanaInicio;
  final int metaTotal;
  final int realizadoTotal;
  final bool completo;
  final int rutinasAdicionalesHoy;
  final List<EjercicioMetaDia> ejercicios;

  const PlanDia({
    required this.fecha,
    required this.diaSemana,
    required this.hayPlan,
    required this.planId,
    required this.modo,
    required this.semanaInicio,
    required this.metaTotal,
    required this.realizadoTotal,
    required this.completo,
    required this.rutinasAdicionalesHoy,
    required this.ejercicios,
  });

  factory PlanDia.fromJson(Map<String, dynamic> json) {
    final lista = json['ejercicios'];
    return PlanDia(
      fecha: _asText(json['fecha']) ?? '',
      diaSemana: _asInt(json['diaSemana']),
      hayPlan: json['hayPlan'] == true,
      planId: json['planId'] == null ? null : _asInt(json['planId']),
      modo: _asText(json['modo']),
      semanaInicio: _asText(json['semanaInicio']),
      metaTotal: _asInt(json['metaTotal']),
      realizadoTotal: _asInt(json['realizadoTotal']),
      completo: json['completo'] == true,
      rutinasAdicionalesHoy: _asInt(json['rutinasAdicionalesHoy']),
      ejercicios: lista is List
          ? lista
              .whereType<Map>()
              .map((item) => EjercicioMetaDia.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList()
          : const [],
    );
  }

  static PlanDia vacio() => const PlanDia(
        fecha: '',
        diaSemana: 0,
        hayPlan: false,
        planId: null,
        modo: null,
        semanaInicio: null,
        metaTotal: 0,
        realizadoTotal: 0,
        completo: false,
        rutinasAdicionalesHoy: 0,
        ejercicios: [],
      );
}

class EjercicioPlanSemanal {
  final int ejercicioId;
  final String nombre;
  final int cantidad;
  final int orden;

  const EjercicioPlanSemanal({
    required this.ejercicioId,
    required this.nombre,
    required this.cantidad,
    required this.orden,
  });

  factory EjercicioPlanSemanal.fromJson(Map<String, dynamic> json) {
    return EjercicioPlanSemanal(
      ejercicioId: _asInt(json['ejercicioId']),
      nombre: _asText(json['nombre']) ?? 'Ejercicio',
      cantidad: _asInt(json['cantidad']),
      orden: _asInt(json['orden']),
    );
  }

  Map<String, dynamic> toJson() => {
        'ejercicioId': ejercicioId,
        'cantidad': cantidad,
      };
}

class DiaPlanSemanal {
  final int diaSemana;
  final List<EjercicioPlanSemanal> ejercicios;

  const DiaPlanSemanal({
    required this.diaSemana,
    required this.ejercicios,
  });

  factory DiaPlanSemanal.fromJson(Map<String, dynamic> json) {
    final lista = json['ejercicios'];
    return DiaPlanSemanal(
      diaSemana: _asInt(json['diaSemana']),
      ejercicios: lista is List
          ? lista
              .whereType<Map>()
              .map((item) => EjercicioPlanSemanal.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList()
          : const [],
    );
  }
}

class PlanSemanalEditor {
  final int? planId;
  final String? modo;
  final String? semanaInicio;
  final String? vigenteDesde;
  final List<DiaPlanSemanal> dias;

  const PlanSemanalEditor({
    required this.planId,
    required this.modo,
    required this.semanaInicio,
    required this.vigenteDesde,
    required this.dias,
  });

  factory PlanSemanalEditor.fromJson(Map<String, dynamic> json) {
    final lista = json['dias'];
    return PlanSemanalEditor(
      planId: json['planId'] == null ? null : _asInt(json['planId']),
      modo: _asText(json['modo']),
      semanaInicio: _asText(json['semanaInicio']),
      vigenteDesde: _asText(json['vigenteDesde']),
      dias: lista is List
          ? lista
              .whereType<Map>()
              .map((item) => DiaPlanSemanal.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList()
          : const [],
    );
  }

  static PlanSemanalEditor vacio() => const PlanSemanalEditor(
        planId: null,
        modo: null,
        semanaInicio: null,
        vigenteDesde: null,
        dias: [],
      );
}
