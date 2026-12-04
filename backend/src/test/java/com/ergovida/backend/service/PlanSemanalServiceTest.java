package com.ergovida.backend.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import com.ergovida.backend.dto.PlanDiaDTO;
import com.ergovida.backend.dto.PlanSemanalDTO;
import com.ergovida.backend.dto.PlanSemanalRequest;
import com.ergovida.backend.model.Ejercicio;
import com.ergovida.backend.model.PausaRealizada;
import com.ergovida.backend.model.PlanEjercicio;
import com.ergovida.backend.model.PlanSemanal;
import com.ergovida.backend.model.TiposActividad;
import com.ergovida.backend.repository.EjercicioRepository;
import com.ergovida.backend.repository.PausaRealizadaRepository;
import com.ergovida.backend.repository.PlanEjercicioRepository;
import com.ergovida.backend.repository.PlanSemanalRepository;

@ExtendWith(MockitoExtension.class)
class PlanSemanalServiceTest {

    private static final LocalDate LUNES = LocalDate.of(2026, 11, 30);

    @Mock
    private PlanSemanalRepository planRepository;
    @Mock
    private PlanEjercicioRepository planEjercicioRepository;
    @Mock
    private EjercicioRepository ejercicioRepository;
    @Mock
    private PausaRealizadaRepository pausaRepository;

    @InjectMocks
    private PlanSemanalService service;

    @Test
    void soloMuestraLosEjerciciosAsignadosYCalculaElProgresoDelDia() {
        PlanSemanal plan = planFijo(1L);
        when(planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc())
                .thenReturn(List.of(plan));
        when(planEjercicioRepository.findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(1L))
                .thenReturn(List.of(
                        new PlanEjercicio(1L, 1, 10L, 5, 0),
                        new PlanEjercicio(1L, 1, 20L, 3, 1)));
        when(ejercicioRepository.findAllById(any()))
                .thenReturn(List.of(ejercicio(10L, "Cuello"), ejercicio(20L, "Hombros")));
        when(pausaRepository.findByUsuarioId(1L)).thenReturn(List.of(
                pausa(1L, 10L, LUNES, TiposActividad.EJERCICIO_DETECTADO),
                pausa(1L, 10L, LUNES, TiposActividad.EJERCICIO_DETECTADO),
                pausa(1L, 10L, LUNES, TiposActividad.EJERCICIO_DETECTADO),
                pausa(1L, 10L, LUNES, TiposActividad.EJERCICIO_DETECTADO),
                pausa(1L, 20L, LUNES, TiposActividad.EJERCICIO_DETECTADO),
                pausa(1L, 99L, LUNES, TiposActividad.EJERCICIO_DETECTADO),
                pausa(1L, null, LUNES, TiposActividad.RUTINA_ADICIONAL),
                pausa(1L, 10L, LUNES.minusDays(1), TiposActividad.EJERCICIO_DETECTADO)));

        PlanDiaDTO resultado = service.progresoDia(1L, LUNES);

        assertTrue(resultado.hayPlan());
        assertEquals(8, resultado.metaTotal());
        assertEquals(5, resultado.realizadoTotal());
        assertFalse(resultado.completo());
        assertEquals(1, resultado.rutinasAdicionalesHoy());
        assertEquals(2, resultado.ejercicios().size());
        assertEquals(10L, resultado.ejercicios().get(0).ejercicioId());
        assertEquals(4, resultado.ejercicios().get(0).realizado());
        assertEquals(20L, resultado.ejercicios().get(1).ejercicioId());
        assertEquals(1, resultado.ejercicios().get(1).realizado());
    }

    @Test
    void seMarcaCompletoCuandoAlcanzaLaMetaAsignada() {
        PlanSemanal plan = planFijo(1L);
        when(planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc())
                .thenReturn(List.of(plan));
        when(planEjercicioRepository.findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(1L))
                .thenReturn(List.of(
                        new PlanEjercicio(1L, 1, 10L, 5, 0),
                        new PlanEjercicio(1L, 1, 20L, 3, 1)));
        when(ejercicioRepository.findAllById(any()))
                .thenReturn(List.of(ejercicio(10L, "Cuello"), ejercicio(20L, "Hombros")));
        List<PausaRealizada> pausas = new java.util.ArrayList<>();
        for (int i = 0; i < 5; i++) {
            pausas.add(pausa(1L, 10L, LUNES, TiposActividad.EJERCICIO_DETECTADO));
        }
        for (int i = 0; i < 3; i++) {
            pausas.add(pausa(1L, 20L, LUNES, TiposActividad.EJERCICIO_DETECTADO));
        }
        when(pausaRepository.findByUsuarioId(1L)).thenReturn(pausas);

        PlanDiaDTO resultado = service.progresoDia(1L, LUNES);

        assertEquals(8, resultado.realizadoTotal());
        assertTrue(resultado.completo());
    }

    @Test
    void sinPlanElDiaQuedaVacioYNoSeInventaMeta() {
        when(planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc())
                .thenReturn(List.of());

        PlanDiaDTO resultado = service.progresoDia(1L, LUNES);

        assertFalse(resultado.hayPlan());
        assertEquals(0, resultado.metaTotal());
        assertEquals(0, resultado.realizadoTotal());
        assertTrue(resultado.ejercicios().isEmpty());
    }

    @Test
    void guardaLaAsignacionDeCadaDiaEnUnaVersionNueva() {
        Ejercicio cuello = ejercicio(10L, "Cuello");
        when(ejercicioRepository.findAll()).thenReturn(List.of(cuello));
        PlanSemanal guardado = planFijo(7L);
        when(planRepository.save(any(PlanSemanal.class))).thenReturn(guardado);
        when(planEjercicioRepository.saveAll(any())).thenAnswer(inv -> inv.getArgument(0));
        when(planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc())
                .thenReturn(List.of(guardado));
        when(planEjercicioRepository.findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(7L))
                .thenReturn(List.of(
                        new PlanEjercicio(7L, 1, 10L, 4, 0),
                        new PlanEjercicio(7L, 3, 10L, 2, 0)));
        when(ejercicioRepository.findAllById(any())).thenReturn(List.of(cuello));

        PlanSemanalRequest request = new PlanSemanalRequest(
                PlanSemanal.MODO_FIJO,
                null,
                List.of(
                        new PlanSemanalRequest.DiaRequest(1, List.of(
                                new PlanSemanalRequest.EjercicioRequest(10L, 4))),
                        new PlanSemanalRequest.DiaRequest(3, List.of(
                                new PlanSemanalRequest.EjercicioRequest(10L, 2)))));

        PlanSemanalDTO resultado = service.guardar(request, 99L);

        ArgumentCaptor<List<PlanEjercicio>> captor = ArgumentCaptor.forClass(List.class);
        verify(planEjercicioRepository).saveAll(captor.capture());
        assertEquals(2, captor.getValue().size());
        assertEquals(1, captor.getValue().get(0).getDiaSemana());
        assertEquals(3, captor.getValue().get(1).getDiaSemana());
        assertEquals(PlanSemanal.MODO_FIJO, resultado.modo());
    }

    @Test
    void elEditorMuestraLaVersionSemanalGuardadaParaEsaSemana() {
        PlanSemanal anterior = planFijo(1L);
        PlanSemanal semanal = new PlanSemanal();
        semanal.setId(9L);
        semanal.setModo(PlanSemanal.MODO_SEMANAL);
        semanal.setSemanaInicio(LUNES);
        // Se guardó el miércoles, pero pertenece a la semana del lunes.
        semanal.setVigenteDesde(Instant.parse("2026-12-02T15:00:00Z"));
        semanal.setActivo(true);

        when(planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc())
                .thenReturn(List.of(semanal, anterior));
        when(planEjercicioRepository.findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(9L))
                .thenReturn(List.of(new PlanEjercicio(9L, 1, 10L, 4, 0)));
        when(ejercicioRepository.findAllById(any()))
                .thenReturn(List.of(ejercicio(10L, "Cuello")));

        PlanSemanalDTO resultado = service.planParaEditar(LUNES);

        assertEquals(9L, resultado.planId());
        assertEquals(PlanSemanal.MODO_SEMANAL, resultado.modo());
        assertEquals(4, resultado.dias().get(0).ejercicios().get(0).cantidad());
    }

    @Test
    void rechazaCantidadesInvalidasAntesDeGuardar() {
        when(ejercicioRepository.findAll()).thenReturn(List.of(ejercicio(10L, "Cuello")));

        PlanSemanalRequest request = new PlanSemanalRequest(
                PlanSemanal.MODO_SEMANAL,
                LUNES,
                List.of(new PlanSemanalRequest.DiaRequest(1, List.of(
                        new PlanSemanalRequest.EjercicioRequest(10L, 0)))));

        ResponseStatusException error = assertThrows(
                ResponseStatusException.class,
                () -> service.guardar(request, 99L));

        assertEquals(HttpStatus.BAD_REQUEST, error.getStatusCode());
    }

    private PlanSemanal planFijo(Long id) {
        PlanSemanal plan = new PlanSemanal();
        plan.setId(id);
        plan.setModo(PlanSemanal.MODO_FIJO);
        plan.setVigenteDesde(Instant.parse("2026-11-30T15:00:00Z"));
        plan.setActivo(true);
        return plan;
    }

    private Ejercicio ejercicio(Long id, String nombre) {
        Ejercicio ejercicio = new Ejercicio();
        ejercicio.setId(id);
        ejercicio.setNombre(nombre);
        ejercicio.setDuracion(5);
        return ejercicio;
    }

    private PausaRealizada pausa(Long usuarioId, Long ejercicioId, LocalDate dia, String tipo) {
        PausaRealizada pausa = new PausaRealizada();
        pausa.setUsuarioId(usuarioId);
        pausa.setEjercicioId(ejercicioId);
        pausa.setFecha(LocalDateTime.of(dia, java.time.LocalTime.of(10, 0)));
        pausa.setCompletada(true);
        pausa.setTipo(tipo);
        return pausa;
    }
}
