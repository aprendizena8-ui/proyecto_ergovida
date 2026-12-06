package com.ergovida.backend.dto;

import java.time.LocalDate;
import java.util.List;

/**
 * Petición de guardado del plan semanal.
 *
 * Cada ejercicio debe indicar la hora de la franja (HH:mm) de un recordatorio
 * global activo del día. duracionMinutos es configurable (por defecto 60).
 */
public record PlanSemanalRequest(
        String modo,
        LocalDate semanaInicio,
        List<DiaRequest> dias) {

    public record DiaRequest(
            Integer diaSemana,
            List<EjercicioRequest> ejercicios) {
    }

    public record EjercicioRequest(
            Long ejercicioId,
            Integer cantidad,
            String hora,
            Integer duracionMinutos,
            Long recordatorioGlobalId) {
    }
}
