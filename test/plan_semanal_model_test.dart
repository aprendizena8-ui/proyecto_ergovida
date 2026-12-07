import 'package:flutter_test/flutter_test.dart';
import 'package:tarea/data/models/plan_semanal_model.dart';

void main() {
  group('PlanDia', () {
    test('interpreta la meta y el progreso por franjas', () {
      final plan = PlanDia.fromJson({
        'fecha': '2026-12-04',
        'diaSemana': 5,
        'hayPlan': true,
        'planId': 7,
        'modo': 'FIJO',
        'metaTotal': 5,
        'realizadoTotal': 3,
        'completo': false,
        'rutinasAdicionalesHoy': 2,
        'franjas': [
          {
            'hora': '14:00',
            'duracionMinutos': 60,
            'estado': 'CUMPLIDO',
            'activa': false,
            'vencida': true,
            'metaTotal': 3,
            'realizadoTotal': 3,
            'ejercicios': [
              {'planEjercicioId': 1, 'ejercicioId': 10, 'nombre': 'Cuello', 'hora': '14:00', 'duracionMinutos': 60, 'cantidad': 3, 'realizado': 3, 'cumplido': true}
            ]
          },
          {
            'hora': '17:00',
            'duracionMinutos': 60,
            'estado': 'NO_CUMPLIDO',
            'activa': false,
            'vencida': true,
            'metaTotal': 2,
            'realizadoTotal': 0,
            'ejercicios': [
              {'planEjercicioId': 2, 'ejercicioId': 20, 'nombre': 'Hombros', 'hora': '17:00', 'duracionMinutos': 60, 'cantidad': 2, 'realizado': 0, 'cumplido': false}
            ]
          }
        ],
        'ejercicios': [
          {'planEjercicioId': 1, 'ejercicioId': 10, 'nombre': 'Cuello', 'hora': '14:00', 'duracionMinutos': 60, 'cantidad': 3, 'realizado': 3, 'cumplido': true},
          {'planEjercicioId': 2, 'ejercicioId': 20, 'nombre': 'Hombros', 'hora': '17:00', 'duracionMinutos': 60, 'cantidad': 2, 'realizado': 0, 'cumplido': false}
        ]
      });

      expect(plan.hayPlan, isTrue);
      expect(plan.franjas, hasLength(2));
      expect(plan.franjas.first.estadoLabel, 'Cumplido');
      expect(plan.franjas.last.estadoLabel, 'No cumplido');
      expect(plan.franjas.last.noCumplida, isTrue);
      expect(plan.ejercicios.first.hora, '14:00');
      expect(plan.estadoGeneral, 'NO_CUMPLIDO');
    });

    test('un día sin plan queda vacío y sin meta inventada', () {
      final plan = PlanDia.fromJson({
        'fecha': '2026-12-04',
        'diaSemana': 5,
        'hayPlan': false,
        'metaTotal': 0,
        'realizadoTotal': 0,
        'completo': false,
        'ejercicios': [],
        'franjas': []
      });

      expect(plan.hayPlan, isFalse);
      expect(plan.ejercicios, isEmpty);
      expect(plan.franjas, isEmpty);
      expect(plan.metaTotal, 0);
      expect(plan.estadoGeneral, 'SIN_PLAN');
    });
  });

  group('PlanSemanal', () {
    test('expone asignaciones con hora para el editor', () {
      final editor = PlanSemanal.fromJson({
        'planId': 3,
        'modo': 'SEMANAL',
        'semanaInicio': '2026-11-30',
        'vigenteDesde': '2026-11-30T15:00:00Z',
        'dias': [
          {
            'diaSemana': 1,
            'ejercicios': [
              {
                'planEjercicioId': 9,
                'ejercicioId': 10,
                'nombre': 'Cuello',
                'cantidad': 4,
                'orden': 0,
                'hora': '14:00',
                'duracionMinutos': 60,
                'recordatorioGlobalId': 5
              }
            ]
          }
        ]
      });

      expect(editor.modo, 'SEMANAL');
      expect(editor.dias.first.ejercicios.single.hora, '14:00');
      expect(editor.dias.first.ejercicios.single.duracionMinutos, 60);
    });

    test('serializa lo que el backend necesita para guardar (incluye hora)', () {
      const item = EjercicioPlanSemanal(
        ejercicioId: 12,
        nombre: 'Piernas',
        cantidad: 9,
        orden: 2,
        hora: '17:00',
        duracionMinutos: 45,
        recordatorioGlobalId: 8,
      );

      expect(item.toJson(), {
        'ejercicioId': 12,
        'cantidad': 9,
        'hora': '17:00',
        'duracionMinutos': 45,
        'recordatorioGlobalId': 8,
      });
    });
  });
}
