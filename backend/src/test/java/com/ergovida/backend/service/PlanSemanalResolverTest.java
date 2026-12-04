package com.ergovida.backend.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.time.Instant;
import java.time.LocalDate;
import java.util.List;

import org.junit.jupiter.api.Test;

import com.ergovida.backend.model.PlanSemanal;

class PlanSemanalResolverTest {

    private static final LocalDate LUNES = LocalDate.of(2026, 11, 30);
    private static final LocalDate MARTES = LUNES.plusDays(1);
    private static final LocalDate LUNES_SIGUIENTE = LUNES.plusWeeks(1);

    @Test
    void elModoFijoSeRepiteTodasLasSemanas() {
        PlanSemanal fijo = plan(1L, PlanSemanal.MODO_FIJO, null, LUNES);

        assertSame(fijo, PlanSemanalResolver.planParaFecha(List.of(fijo), LUNES));
        assertSame(fijo, PlanSemanalResolver.planParaFecha(List.of(fijo), MARTES));
        assertSame(fijo, PlanSemanalResolver.planParaFecha(List.of(fijo), LUNES_SIGUIENTE));
    }

    @Test
    void elPlanSemanalAplicaSoloDesdeSuLunes() {
        PlanSemanal semanal = plan(2L, PlanSemanal.MODO_SEMANAL, LUNES, LUNES);

        assertNull(PlanSemanalResolver.planParaFecha(List.of(semanal), LUNES.minusDays(1)));
        assertSame(semanal, PlanSemanalResolver.planParaFecha(List.of(semanal), LUNES));
        assertSame(semanal, PlanSemanalResolver.planParaFecha(List.of(semanal), MARTES));
    }

    @Test
    void unPlanSemanalFuturoNoAfectaLaSemanaActual() {
        PlanSemanal fijo = plan(1L, PlanSemanal.MODO_FIJO, null, LUNES);
        PlanSemanal futuro = plan(3L, PlanSemanal.MODO_SEMANAL, LUNES_SIGUIENTE, LUNES);

        assertSame(fijo, PlanSemanalResolver.planParaFecha(List.of(fijo, futuro), MARTES));
        assertSame(futuro, PlanSemanalResolver.planParaFecha(List.of(fijo, futuro), LUNES_SIGUIENTE));
    }

    @Test
    void siNoHayPlanNuevoSeUsaElUltimoSemanalDejado() {
        PlanSemanal semanal = plan(4L, PlanSemanal.MODO_SEMANAL, LUNES, LUNES);

        assertSame(semanal, PlanSemanalResolver.planParaFecha(List.of(semanal), LUNES.plusWeeks(3)));
    }

    @Test
    void unCambioDeModoAplicaDesdeEseMomentoHaciaAdelante() {
        PlanSemanal fijoAnterior = plan(1L, PlanSemanal.MODO_FIJO, null, LUNES);
        PlanSemanal semanal = plan(5L, PlanSemanal.MODO_SEMANAL, LUNES, MARTES);

        assertSame(fijoAnterior, PlanSemanalResolver.planParaFecha(List.of(fijoAnterior, semanal), LUNES));
        assertSame(semanal, PlanSemanalResolver.planParaFecha(List.of(fijoAnterior, semanal), MARTES));
    }

    @Test
    void elUltimoGuardadoGanaCuandoHayEmpateDeVigencia() {
        PlanSemanal primero = plan(1L, PlanSemanal.MODO_FIJO, null, LUNES);
        PlanSemanal segundo = plan(2L, PlanSemanal.MODO_FIJO, null, LUNES);

        assertSame(segundo, PlanSemanalResolver.planParaFecha(List.of(primero, segundo), MARTES));
    }

    @Test
    void lunesDeNormalizaCualquierDiaDeLaSemana() {
        assertEquals(LUNES, PlanSemanalResolver.lunesDe(MARTES));
        assertEquals(1, PlanSemanalResolver.diaSemanaIso(LUNES));
        assertTrue(PlanSemanalResolver.lunesDe(LocalDate.of(2026, 12, 6))
                .equals(LocalDate.of(2026, 11, 30)));
    }

    private PlanSemanal plan(Long id, String modo, LocalDate semanaInicio, LocalDate vigencia) {
        PlanSemanal plan = new PlanSemanal();
        plan.setId(id);
        plan.setModo(modo);
        plan.setSemanaInicio(semanaInicio);
        plan.setVigenteDesde(Instant.parse(vigencia + "T15:00:00Z"));
        plan.setActivo(true);
        return plan;
    }
}
