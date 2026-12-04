package com.ergovida.backend.dto;

import java.time.LocalDate;
import java.util.List;

/**
 * Petición de guardado del plan semanal.
 *
 * En modo SEMANAL {@code semanaInicio} debe ser el lunes de la semana. En modo
 * FIJO se ignora y se guarda como null.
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
            Integer cantidad) {
    }
}
