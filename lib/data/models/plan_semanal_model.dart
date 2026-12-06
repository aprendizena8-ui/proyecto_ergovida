/// Modelos del planificador semanal del Líder SST y de la meta diaria.
///
/// El backend es la fuente de verdad: aquí solo se interpretan las respuestas
/// ya validadas (qué ejercicios aplican hoy y cuántos cuentan para SST).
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

String estadoFranjaLabel(String estado) {
  switch (estado) {
    case 'CUMPLIDO':
      return 'Cumplido';
    case 'NO_CUMPLIDO':
      return 'No cumplido';
    default:
      return 'Pendiente';
  }
}

class EjercicioMetaDia {
  final int planEjercicioId;
  final int ejercicioId;
  final String nombre;
  final String? descripcion;
  final int duracion;
  final String? categoria;
  final String? hora; // HH:mm
  final int duracionMinutos;
  final int cantidad;
  final int realizado;
  final bool cumplido;

  const EjercicioMetaDia({
    required this.planEjercicioId,
    required this.ejercicioId,
    required this.nombre,
    required this.descripcion,
    required this.duracion,
    required this.categoria,
    required this.hora,
    required this.duracionMinutos,
    required this.cantidad,
    required this.realizado,
    required this.cumplido,
  });

  factory EjercicioMetaDia.fromJson(Map<String, dynamic> json) {
    return EjercicioMetaDia(
      planEjercicioId: _asInt(json['planEjercicioId']),
      ejercicioId: _asInt(json['ejercicioId']),
      nombre: _asText(json['nombre']) ?? 'Ejercicio',
      descripcion: _asText(json['descripcion']),
      duracion: _asInt(json['duracion']),
      categoria: _asText(json['categoria']),
      hora: _asText(json['hora']),
      duracionMinutos: _asInt(json['duracionMinutos']) == 0 ? 60 : _asInt(json['duracionMinutos']),
      cantidad: _asInt(json['cantidad']),
      realizado: _asInt(json['realizado']),
      cumplido: json['cumplido'] == true,
    );
  }

  bool get esDetectable =>
      descripcion != null && descripcion!.trim().isNotEmpty && duracion > 0;
}

class FranjaMetaDia {
  final String hora;
  final int duracionMinutos;
  final String estado; // PENDIENTE | CUMPLIDO | NO_CUMPLIDO
  final int segundosRestantes;
  final bool activa;
  final bool vencida;
  final int metaTotal;
  final int realizadoTotal;
  final List<EjercicioMetaDia> ejercicios;

  const FranjaMetaDia({
    required this.hora,
    required this.duracionMinutos,
    required this.estado,
    required this.segundosRestantes,
    required this.activa,
    required this.vencida,
    required this.metaTotal,
    required this.realizadoTotal,
    required this.ejercicios,
  });

  factory FranjaMetaDia.fromJson(Map<String, dynamic> json) {
    final raw = json['ejercicios'];
    return FranjaMetaDia(
      hora: _asText(json['hora']) ?? '00:00',
      duracionMinutos: _asInt(json['duracionMinutos']) == 0 ? 60 : _asInt(json['duracionMinutos']),
      estado: _asText(json['estado']) ?? 'PENDIENTE',
      segundosRestantes: _asInt(json['segundosRestantes']),
      activa: json['activa'] == true,
      vencida: json['vencida'] == true,
      metaTotal: _asInt(json['metaTotal']),
      realizadoTotal: _asInt(json['realizadoTotal']),
      ejercicios: raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(EjercicioMetaDia.fromJson)
              .toList()
          : const [],
    );
  }

  String get estadoLabel => estadoFranjaLabel(estado);
  bool get completa => estado == 'CUMPLIDO';
  bool get noCumplida => estado == 'NO_CUMPLIDO';
  bool get pendiente => estado == 'PENDIENTE';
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
  final List<FranjaMetaDia> franjas;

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
    required this.franjas,
  });

  factory PlanDia.fromJson(Map<String, dynamic> json) {
    final raw = json['ejercicios'];
    final rawFranjas = json['franjas'];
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
      ejercicios: raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(EjercicioMetaDia.fromJson)
              .toList()
          : const [],
      franjas: rawFranjas is List
          ? rawFranjas
              .whereType<Map<String, dynamic>>()
              .map(FranjaMetaDia.fromJson)
              .toList()
          : const [],
    );
  }

  static PlanDia vacio(String fecha, int diaSemana) {
    return PlanDia(
      fecha: fecha,
      diaSemana: diaSemana,
      hayPlan: false,
      planId: null,
      modo: null,
      semanaInicio: null,
      metaTotal: 0,
      realizadoTotal: 0,
      completo: false,
      rutinasAdicionalesHoy: 0,
      ejercicios: const [],
      franjas: const [],
    );
  }

  bool get tieneMeta => hayPlan && metaTotal > 0;
  String get estadoGeneral {
    if (!tieneMeta) return 'SIN_PLAN';
    if (completo) return 'CUMPLIDO';
    // Si todas las franjas vencieron y no está completo => no cumplido.
    final pendientes = franjas.where((f) => f.pendiente).toList();
    final vencidas = franjas.where((f) => f.noCumplida).toList();
    if (pendientes.isEmpty && vencidas.isNotEmpty) return 'NO_CUMPLIDO';
    return 'PENDIENTE';
  }
}

class EjercicioPlanSemanal {
  final int planEjercicioId;
  final int ejercicioId;
  final String nombre;
  final int cantidad;
  final int orden;
  final String? hora; // HH:mm
  final int duracionMinutos;
  final int? recordatorioGlobalId;

  const EjercicioPlanSemanal({
    this.planEjercicioId = 0,
    required this.ejercicioId,
    required this.nombre,
    required this.cantidad,
    required this.orden,
    this.hora,
    this.duracionMinutos = 60,
    this.recordatorioGlobalId,
  });

  factory EjercicioPlanSemanal.fromJson(Map<String, dynamic> json) {
    return EjercicioPlanSemanal(
      planEjercicioId: _asInt(json['planEjercicioId']),
      ejercicioId: _asInt(json['ejercicioId']),
      nombre: _asText(json['nombre']) ?? 'Ejercicio',
      cantidad: _asInt(json['cantidad']),
      orden: _asInt(json['orden']),
      hora: _asText(json['hora']),
      duracionMinutos: _asInt(json['duracionMinutos']) == 0 ? 60 : _asInt(json['duracionMinutos']),
      recordatorioGlobalId: json['recordatorioGlobalId'] == null ? null : _asInt(json['recordatorioGlobalId']),
    );
  }

  Map<String, dynamic> toJson() => {
        'ejercicioId': ejercicioId,
        'cantidad': cantidad,
        'hora': hora,
        'duracionMinutos': duracionMinutos,
        'recordatorioGlobalId': recordatorioGlobalId,
      };

  EjercicioPlanSemanal copyWith({
    int? planEjercicioId,
    int? ejercicioId,
    String? nombre,
    int? cantidad,
    int? orden,
    String? hora,
    int? duracionMinutos,
    int? recordatorioGlobalId,
  }) {
    return EjercicioPlanSemanal(
      planEjercicioId: planEjercicioId ?? this.planEjercicioId,
      ejercicioId: ejercicioId ?? this.ejercicioId,
      nombre: nombre ?? this.nombre,
      cantidad: cantidad ?? this.cantidad,
      orden: orden ?? this.orden,
      hora: hora ?? this.hora,
      duracionMinutos: duracionMinutos ?? this.duracionMinutos,
      recordatorioGlobalId: recordatorioGlobalId ?? this.recordatorioGlobalId,
    );
  }
}

class DiaPlanSemanal {
  final int diaSemana;
  final List<EjercicioPlanSemanal> ejercicios;

  const DiaPlanSemanal({required this.diaSemana, required this.ejercicios});

  factory DiaPlanSemanal.fromJson(Map<String, dynamic> json) {
    final raw = json['ejercicios'];
    return DiaPlanSemanal(
      diaSemana: _asInt(json['diaSemana']),
      ejercicios: raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(EjercicioPlanSemanal.fromJson)
              .toList()
          : const [],
    );
  }
}

class PlanSemanal {
  final int? planId;
  final String? modo;
  final String? semanaInicio;
  final String? vigenteDesde;
  final List<DiaPlanSemanal> dias;

  const PlanSemanal({
    required this.planId,
    required this.modo,
    required this.semanaInicio,
    required this.vigenteDesde,
    required this.dias,
  });

  factory PlanSemanal.fromJson(Map<String, dynamic> json) {
    final raw = json['dias'];
    return PlanSemanal(
      planId: json['planId'] == null ? null : _asInt(json['planId']),
      modo: _asText(json['modo']),
      semanaInicio: _asText(json['semanaInicio']),
      vigenteDesde: _asText(json['vigenteDesde']),
      dias: raw is List
          ? raw.whereType<Map<String, dynamic>>().map(DiaPlanSemanal.fromJson).toList()
          : const [],
    );
  }

  bool get esSemanal => modo == 'SEMANAL';
}
