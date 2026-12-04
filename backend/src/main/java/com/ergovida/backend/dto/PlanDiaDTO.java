package com.ergovida.backend.dto;

import java.util.List;

/**
 * Meta y progreso de un día concreto para un usuario.
 *
 * El backend calcula {@code realizado} con la misma regla que usa la líder:
 * solo ejercicios detectados, confirmados y del día en zona America/Bogota.
 */
public record PlanDiaDTO(
        String fecha,
        int diaSemana,
        boolean hayPlan,
        Long planId,
        String modo,
        String semanaInicio,
        int metaTotal,
        int realizadoTotal,
        boolean completo,
        long rutinasAdicionalesHoy,
        List<EjercicioDiaDTO> ejercicios) {

    public record EjercicioDiaDTO(
            Long ejercicioId,
            String nombre,
            String descripcion,
            Integer duracion,
            String categoria,
            int cantidad,
            int realizado,
            boolean cumplido) {
    }
}
