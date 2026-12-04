import 'package:flutter_test/flutter_test.dart';
import 'package:tarea/data/models/plan_semanal_model.dart';

void main() {
  group('PlanDia', () {
    test('interpreta la meta y el progreso de los ejercicios asignados', () {
      final plan = PlanDia.fromJson({
        'fecha': '2026-12-04',
        'diaSemana': 5,
        'hayPlan': true,
        'planId': 7,
        'modo': 'FIJO',
        'metaTotal': 18,
        'realizadoTotal': 12,
        'completo': false,
        'rutinasAdicionalesHoy': 2,
        'ejercicios': [
          {
            'ejercicioId': 10,
            'nombre': 'Movilidad de cuello',
            'cantidad': 10,
            'realizado': 10,
            'cumplido': true,
          },
          {
            'ejercicioId': 20,
            'nombre': 'Estiramiento de hombros',
            'cantidad': 8,
            'realizado': 2,
            'cumplido': false,
          },
        ],
      });

      expect(plan.hayPlan, isTrue);
      expect(plan.modo, 'FIJO');
      expect(plan.metaTotal, 18);
      expect(plan.realizadoTotal, 12);
      expect(plan.completo, isFalse);
      expect(plan.rutinasAdicionalesHoy, 2);
      expect(plan.ejercicios, hasLength(2));
      expect(plan.ejercicios.first.etiquetaProgreso, '10 de 10');
      expect(plan.ejercicios.last.cumplido, isFalse);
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
      });

      expect(plan.hayPlan, isFalse);
      expect(plan.ejercicios, isEmpty);
      expect(plan.metaTotal, 0);
      expect(plan.ejercicios.where((item) => item.cumplido), isEmpty);
    });

    test('tolera respuestas incompletas del backend', () {
      final plan = PlanDia.fromJson({
        'hayPlan': true,
        'metaTotal': '6',
        'realizadoTotal': 3,
        'ejercicios': [
          {'ejercicioId': '15', 'cantidad': '6', 'realizado': 3},
          'valor-invalido',
        ],
      });

      expect(plan.metaTotal, 6);
      expect(plan.realizadoTotal, 3);
      expect(plan.ejercicios, hasLength(1));
      expect(plan.ejercicios.first.nombre, 'Ejercicio');
      expect(plan.ejercicios.first.cumplido, isFalse);
    });
  });

  group('PlanSemanalEditor', () {
    test('expone los siete días y sus asignaciones para la líder', () {
      final editor = PlanSemanalEditor.fromJson({
        'planId': 3,
        'modo': 'SEMANAL',
        'semanaInicio': '2026-11-30',
        'vigenteDesde': '2026-11-30T15:00:00Z',
        'dias': [
          {
            'diaSemana': 1,
            'ejercicios': [
              {
                'ejercicioId': 10,
                'nombre': 'Cuello',
                'cantidad': 4,
                'orden': 0,
              },
            ],
          },
          {
            'diaSemana': 7,
            'ejercicios': [],
          },
        ],
      });

      expect(editor.modo, 'SEMANAL');
      expect(editor.semanaInicio, '2026-11-30');
      expect(editor.dias, hasLength(2));
      expect(editor.dias.first.ejercicios.single.cantidad, 4);
      expect(editor.dias.last.ejercicios, isEmpty);
    });

    test('serializa solo lo que el backend necesita para guardar', () {
      const item = EjercicioPlanSemanal(
        ejercicioId: 12,
        nombre: 'Piernas',
        cantidad: 9,
        orden: 2,
      );

      expect(item.toJson(), {'ejercicioId': 12, 'cantidad': 9});
    });
  });
}
