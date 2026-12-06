package com.ergovida.backend.dto;

import java.util.List;

/** Plan completo (lunes a domingo) que se muestra en el editor del Líder SST. */
public record PlanSemanalDTO(
        Long planId,
        String modo,
        String semanaInicio,
        String vigenteDesde,
        List<DiaDTO> dias) {

    public record DiaDTO(int diaSemana, List<EjercicioDTO> ejercicios) {
    }

    public record EjercicioDTO(
            Long planEjercicioId,
            Long ejercicioId,
            String nombre,
            Integer cantidad,
            Integer orden,
            String hora,
            Integer duracionMinutos,
            Long recordatorioGlobalId) {
    }
}
