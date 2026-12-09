package com.ergovida.backend.service;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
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
import com.ergovida.backend.model.RecordatorioGlobal;
import com.ergovida.backend.model.TiposActividad;
import com.ergovida.backend.repository.EjercicioRepository;
import com.ergovida.backend.repository.PausaRealizadaRepository;
import com.ergovida.backend.repository.PlanEjercicioRepository;
import com.ergovida.backend.repository.PlanSemanalRepository;
import com.ergovida.backend.repository.RecordatorioGlobalRepository;

@ExtendWith(MockitoExtension.class)
class PlanSemanalServiceTest {

    private static final LocalDate LUNES = LocalDate.of(2026, 11, 30); // lunes

    @Mock private PlanSemanalRepository planRepository;
    @Mock private PlanEjercicioRepository planEjercicioRepository;
    @Mock private EjercicioRepository ejercicioRepository;
    @Mock private PausaRealizadaRepository pausaRepository;
    @Mock private RecordatorioGlobalRepository recordatorioRepository;

    @InjectMocks
    private PlanSemanalService service;

    @Test
    void asignacionConHoraCalculaFranjaYCumplimiento() {
        PlanSemanal plan = planFijo(1L);
        when(planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc()).thenReturn(List.of(plan));
        PlanEjercicio pe = planEj(100L, 1L, 1, 10L, 5, 0, LocalTime.of(14, 0), 60);
        when(planEjercicioRepository.findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(1L)).thenReturn(List.of(pe));
        when(ejercicioRepository.findAllById(any())).thenReturn(List.of(ejercicio(10L, "Cuello")));

        // 5 registros dentro de la franja 14:00-15:00, marcados cuenta_sst y con plan_ejercicio_id
        when(pausaRepository.findByUsuarioId(1L)).thenReturn(List.of(
                pausaSst(1L, 10L, LUNES.atTime(14, 10), 100L),
                pausaSst(1L, 10L, LUNES.atTime(14, 20), 100L),
                pausaSst(1L, 10L, LUNES.atTime(14, 30), 100L),
                pausaSst(1L, 10L, LUNES.atTime(14, 40), 100L),
                pausaSst(1L, 10L, LUNES.atTime(14, 50), 100L)
        ));

        PlanDiaDTO resultado = service.progresoDia(1L, LUNES);

        assertTrue(resultado.hayPlan());
        assertEquals(1, resultado.franjas().size());
        PlanDiaDTO.FranjaDiaDTO franja = resultado.franjas().get(0);
        assertEquals("14:00", franja.hora());
        assertEquals(PlanSemanalService.ESTADO_CUMPLIDO, franja.estado());
        assertEquals(5, franja.realizadoTotal());
        assertTrue(resultado.completo());
    }

    @Test
    void ejercicioDentroDeFranjaCuentaParaSst() {
        PlanSemanal plan = planFijo(1L);
        when(planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc()).thenReturn(List.of(plan));
        PlanEjercicio pe = planEj(100L, 1L, 1, 10L, 2, 0, LocalTime.of(14, 0), 60);
        when(planEjercicioRepository.findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(1L)).thenReturn(List.of(pe));
        when(pausaRepository.findByUsuarioId(1L)).thenReturn(List.of());

        PlanSemanalService.ResultadoSst r = service.evaluarRegistroSst(1L, 10L, LUNES.atTime(14, 30));

        assertTrue(r.cuentaSst());
        assertEquals(100L, r.planEjercicioId());
    }

    @Test
    void ejercicioFueraDeFranjaNoCuentaParaSst_practicaLibre() {
        PlanSemanal plan = planFijo(1L);
        when(planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc()).thenReturn(List.of(plan));
        PlanEjercicio pe = planEj(100L, 1L, 1, 10L, 2, 0, LocalTime.of(14, 0), 60);
        when(planEjercicioRepository.findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(1L)).thenReturn(List.of(pe));

        // 13:59 (antes) y 15:00 (fin, exclusivo) no cuentan
        assertFalse(service.evaluarRegistroSst(1L, 10L, LUNES.atTime(13, 59)).cuentaSst());
        assertFalse(service.evaluarRegistroSst(1L, 10L, LUNES.atTime(15, 0)).cuentaSst());
        assertFalse(service.evaluarRegistroSst(1L, 10L, LUNES.atTime(18, 0)).cuentaSst());
    }

    @Test
    void franjaVencidaNoSeRecuperaYQuedaNoCumplida() {
        PlanSemanal plan = planFijo(1L);
        when(planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc()).thenReturn(List.of(plan));
        PlanEjercicio pe = planEj(100L, 1L, 1, 10L, 2, 0, LocalTime.of(14, 0), 60);
        when(planEjercicioRepository.findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(1L)).thenReturn(List.of(pe));
        when(ejercicioRepository.findAllById(any())).thenReturn(List.of(ejercicio(10L, "Cuello")));

        // Solo 1 de 2 y ya pasó la franja (consultamos un día pasado)
        when(pausaRepository.findByUsuarioId(1L)).thenReturn(List.of(
                pausaSst(1L, 10L, LUNES.atTime(14, 10), 100L)
        ));

        PlanDiaDTO resultado = service.progresoDia(1L, LUNES);

        PlanDiaDTO.FranjaDiaDTO franja = resultado.franjas().get(0);
        assertEquals(PlanSemanalService.ESTADO_NO_CUMPLIDO, franja.estado());
        assertTrue(franja.vencida());
        assertFalse(franja.activa());
        assertFalse(resultado.completo());

        // Intento de registrar después de la franja: servidor no lo cuenta para SST
        assertFalse(service.evaluarRegistroSst(1L, 10L, LUNES.atTime(16, 0)).cuentaSst());
    }

    @Test
    void guardaAsignacionConHoraYDuracion() {
        when(ejercicioRepository.findAll()).thenReturn(List.of(ejercicio(10L, "Cuello")));
        when(recordatorioRepository.findByActivoTrueOrderByHoraAsc()).thenReturn(List.of(recordatorio(5L, LocalTime.of(14, 0), "1,2,3,4,5")));
        PlanSemanal guardado = planFijo(7L);
        when(planRepository.save(any(PlanSemanal.class))).thenReturn(guardado);
        when(planEjercicioRepository.saveAll(any())).thenAnswer(inv -> inv.getArgument(0));
        when(planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc()).thenReturn(List.of(guardado));
        PlanEjercicio pe = planEj(200L, 7L, 1, 10L, 4, 0, LocalTime.of(14, 0), 60);
        pe.setRecordatorioGlobalId(5L);
        when(planEjercicioRepository.findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(7L)).thenReturn(List.of(pe));
        when(ejercicioRepository.findAllById(any())).thenReturn(List.of(ejercicio(10L, "Cuello")));

        PlanSemanalRequest request = new PlanSemanalRequest(
                PlanSemanal.MODO_FIJO,
                null,
                List.of(new PlanSemanalRequest.DiaRequest(1, List.of(
                        new PlanSemanalRequest.EjercicioRequest(10L, 4, "14:00", 60, 5L)))));

        PlanSemanalDTO resultado = service.guardar(request, 99L);

        ArgumentCaptor<List<PlanEjercicio>> captor = ArgumentCaptor.forClass(List.class);
        verify(planEjercicioRepository).saveAll(captor.capture());
        PlanEjercicio guardada = (PlanEjercicio) captor.getValue().get(0);
        assertEquals(LocalTime.of(14, 0), guardada.getHora());
        assertEquals(60, guardada.getDuracionMinutos());
        assertEquals(5L, guardada.getRecordatorioGlobalId());
        assertEquals("14:00", resultado.dias().get(0).ejercicios().get(0).hora());
    }

    @Test
    void rechazaEjercicioSinHora() {
        when(ejercicioRepository.findAll()).thenReturn(List.of(ejercicio(10L, "Cuello")));
        PlanSemanalRequest request = new PlanSemanalRequest(
                PlanSemanal.MODO_FIJO,
                null,
                List.of(new PlanSemanalRequest.DiaRequest(1, List.of(
                        new PlanSemanalRequest.EjercicioRequest(10L, 2, null, 60, null)))));
        ResponseStatusException error = assertThrows(ResponseStatusException.class, () -> service.guardar(request, 1L));
        assertEquals(HttpStatus.BAD_REQUEST, error.getStatusCode());
        assertTrue(error.getReason().contains("hora"));
    }

    @Test
    void rechazaHoraQueNoCoincideConRecordatorioDelDia() {
        when(ejercicioRepository.findAll()).thenReturn(List.of(ejercicio(10L, "Cuello")));
        // recordatorio solo lunes 14:00
        when(recordatorioRepository.findByActivoTrueOrderByHoraAsc()).thenReturn(List.of(recordatorio(5L, LocalTime.of(14, 0), "1")));
        PlanSemanalRequest request = new PlanSemanalRequest(
                PlanSemanal.MODO_FIJO,
                null,
                List.of(new PlanSemanalRequest.DiaRequest(1, List.of(
                        new PlanSemanalRequest.EjercicioRequest(10L, 2, "17:00", 60, null)))));
        ResponseStatusException error = assertThrows(ResponseStatusException.class, () -> service.guardar(request, 1L));
        assertEquals(HttpStatus.BAD_REQUEST, error.getStatusCode());
        assertTrue(error.getReason().contains("recordatorio"));
    }

    @Test
    void rechazaFranjasSolapadas() {
        when(ejercicioRepository.findAll()).thenReturn(List.of(ejercicio(10L, "Cuello"), ejercicio(20L, "Hombros")));
        // no se consulta recordatorios: la validación falla antes por solapamiento
        PlanSemanalRequest request = new PlanSemanalRequest(
                PlanSemanal.MODO_FIJO,
                null,
                List.of(new PlanSemanalRequest.DiaRequest(1, List.of(
                        new PlanSemanalRequest.EjercicioRequest(10L, 1, "14:00", 60, 1L),
                        new PlanSemanalRequest.EjercicioRequest(20L, 1, "14:30", 60, 2L)))));
        ResponseStatusException error = assertThrows(ResponseStatusException.class, () -> service.guardar(request, 1L));
        assertEquals(HttpStatus.BAD_REQUEST, error.getStatusCode());
        assertTrue(error.getReason().toLowerCase().contains("solap"));
    }

    @Test
    void aceptaLaMismaFranjaConDuracionesDistintas() {
        when(ejercicioRepository.findAll()).thenReturn(List.of(ejercicio(10L, "Cuello"), ejercicio(20L, "Hombros")));
        when(recordatorioRepository.findByActivoTrueOrderByHoraAsc())
                .thenReturn(List.of(recordatorio(5L, LocalTime.of(14, 0), "1")));
        PlanSemanal guardado = planFijo(7L);
        when(planRepository.save(any(PlanSemanal.class))).thenReturn(guardado);
        when(planEjercicioRepository.saveAll(any())).thenAnswer(inv -> inv.getArgument(0));
        when(planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc()).thenReturn(List.of(guardado));
        PlanEjercicio pe = planEj(200L, 7L, 1, 10L, 4, 0, LocalTime.of(14, 0), 60);
        when(planEjercicioRepository.findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(7L)).thenReturn(List.of(pe));
        when(ejercicioRepository.findAllById(any())).thenReturn(List.of(ejercicio(10L, "Cuello")));

        // Dos ejercicios en la MISMA franja (14:00) con duraciones distintas:
        // la franja usa la mayor, así que no hay solapamiento real.
        PlanSemanalRequest request = new PlanSemanalRequest(
                PlanSemanal.MODO_FIJO,
                null,
                List.of(new PlanSemanalRequest.DiaRequest(1, List.of(
                        new PlanSemanalRequest.EjercicioRequest(10L, 4, "14:00", 60, 5L),
                        new PlanSemanalRequest.EjercicioRequest(20L, 3, "14:00", 30, 5L)))));

        assertDoesNotThrow(() -> service.guardar(request, 99L));
    }

    @Test
    void elEditorMuestraLaVersionSemanalGuardadaParaEsaSemana() {
        PlanSemanal anterior = planFijo(1L);
        PlanSemanal semanal = new PlanSemanal();
        semanal.setId(9L);
        semanal.setModo(PlanSemanal.MODO_SEMANAL);
        semanal.setSemanaInicio(LUNES);
        semanal.setVigenteDesde(Instant.parse("2026-12-02T15:00:00Z"));
        semanal.setActivo(true);

        when(planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc()).thenReturn(List.of(semanal, anterior));
        PlanEjercicio pe = planEj(300L, 9L, 1, 10L, 4, 0, LocalTime.of(14, 0), 60);
        when(planEjercicioRepository.findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(9L)).thenReturn(List.of(pe));
        when(ejercicioRepository.findAllById(any())).thenReturn(List.of(ejercicio(10L, "Cuello")));

        PlanSemanalDTO resultado = service.planParaEditar(LUNES);

        assertEquals(9L, resultado.planId());
        assertEquals("14:00", resultado.dias().get(0).ejercicios().get(0).hora());
    }

    private PlanSemanal planFijo(Long id) {
        PlanSemanal plan = new PlanSemanal();
        plan.setId(id);
        plan.setModo(PlanSemanal.MODO_FIJO);
        plan.setVigenteDesde(Instant.parse("2026-11-30T15:00:00Z"));
        plan.setActivo(true);
        return plan;
    }

    private PlanEjercicio planEj(Long id, Long planId, int dia, Long ejId, int cantidad, int orden, LocalTime hora, int duracion) {
        PlanEjercicio pe = new PlanEjercicio(planId, dia, ejId, cantidad, orden);
        pe.setId(id);
        pe.setHora(hora);
        pe.setDuracionMinutos(duracion);
        return pe;
    }

    private Ejercicio ejercicio(Long id, String nombre) {
        Ejercicio ejercicio = new Ejercicio();
        ejercicio.setId(id);
        ejercicio.setNombre(nombre);
        ejercicio.setDuracion(5);
        return ejercicio;
    }

    private RecordatorioGlobal recordatorio(Long id, LocalTime hora, String dias) {
        RecordatorioGlobal r = new RecordatorioGlobal();
        r.setId(id);
        r.setHora(hora);
        r.setDiasSemana(dias);
        r.setActivo(true);
        r.setMensaje("x");
        return r;
    }

    private PausaRealizada pausaSst(Long usuarioId, Long ejercicioId, LocalDateTime fecha, Long planEjercicioId) {
        PausaRealizada pausa = new PausaRealizada();
        pausa.setUsuarioId(usuarioId);
        pausa.setEjercicioId(ejercicioId);
        pausa.setFecha(fecha);
        pausa.setCompletada(true);
        pausa.setTipo(TiposActividad.EJERCICIO_DETECTADO);
        pausa.setCuentaSst(true);
        pausa.setPlanEjercicioId(planEjercicioId);
        return pausa;
    }
}

