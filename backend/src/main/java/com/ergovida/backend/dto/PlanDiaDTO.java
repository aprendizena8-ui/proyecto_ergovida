package com.ergovida.backend.dto;

import java.util.List;

/**
 * Meta y progreso de un día concreto para un usuario.
 *
 * El backend calcula realizado/cumplido con su propia hora (America/Bogota).
 * Una franja cuenta para SST solo cuando el ejercicio detectado se completó
 * dentro de [hora, hora + duracionMinutos).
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
        List<EjercicioDiaDTO> ejercicios,
        List<FranjaDiaDTO> franjas) {

    public record FranjaDiaDTO(
            String hora,
            int duracionMinutos,
            String estado,
            int segundosRestantes,
            boolean activa,
            boolean vencida,
            int metaTotal,
            int realizadoTotal,
            List<EjercicioDiaDTO> ejercicios) {
    }

    public record EjercicioDiaDTO(
            Long planEjercicioId,
            Long ejercicioId,
            String nombre,
            String descripcion,
            Integer duracion,
            String categoria,
            String hora,
            int duracionMinutos,
            int cantidad,
            int realizado,
            boolean cumplido) {
    }
}
