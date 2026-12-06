package com.ergovida.backend.service;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

import java.time.LocalDateTime;
import java.util.Optional;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import com.ergovida.backend.dto.PausaRequest;
import com.ergovida.backend.model.Ejercicio;
import com.ergovida.backend.model.Estadistica;
import com.ergovida.backend.model.PausaRealizada;
import com.ergovida.backend.model.TiposActividad;
import com.ergovida.backend.repository.EjercicioRepository;
import com.ergovida.backend.repository.EstadisticaRepository;
import com.ergovida.backend.repository.PausaRealizadaRepository;
import com.ergovida.backend.repository.UserRepository;

@ExtendWith(MockitoExtension.class)
class PausaServiceTest {

    @Mock private PausaRealizadaRepository pausaRepo;
    @Mock private EstadisticaRepository estadisticaRepo;
    @Mock private EjercicioRepository ejercicioRepo;
    @Mock private UserRepository userRepo;
    @Mock private PlanSemanalService planSemanalService;

    @InjectMocks
    private PausaService service;

    @Test
    void guardaRutinaSinContarParaSstNiConsultarPlan() {
        when(userRepo.existsById(1L)).thenReturn(true);
        when(ejercicioRepo.findById(10L)).thenReturn(Optional.of(ejercicio(10L)));
        when(pausaRepo.save(any(PausaRealizada.class))).thenAnswer(inv -> inv.getArgument(0));
        when(estadisticaRepo.findByUsuarioIdAndFecha(anyLong(), any())).thenReturn(null);

        PausaRealizada guardada = service.registrar(new PausaRequest(1L, 10L, true, TiposActividad.RUTINA_ADICIONAL));

        assertEquals(TiposActividad.RUTINA_ADICIONAL, guardada.getTipo());
        assertFalse(Boolean.TRUE.equals(guardada.getCuentaSst()));
        assertNull(guardada.getPlanEjercicioId());
        verify(planSemanalService, never()).evaluarRegistroSst(any(), any(), any());
        // rutina sí suma a estadísticas personales
        verify(estadisticaRepo).save(any(Estadistica.class));
    }

    @Test
    void ejercicioDentroDeFranjaCuentaParaSst() {
        when(userRepo.existsById(1L)).thenReturn(true);
        when(ejercicioRepo.findById(10L)).thenReturn(Optional.of(ejercicio(10L)));
        when(pausaRepo.save(any(PausaRealizada.class))).thenAnswer(inv -> inv.getArgument(0));
        when(estadisticaRepo.findByUsuarioIdAndFecha(anyLong(), any())).thenReturn(null);
        when(planSemanalService.evaluarRegistroSst(eq(1L), eq(10L), any(LocalDateTime.class)))
                .thenReturn(new PlanSemanalService.ResultadoSst(true, 77L));

        PausaRealizada guardada = service.registrar(new PausaRequest(1L, 10L, true, TiposActividad.EJERCICIO_DETECTADO));

        assertTrue(Boolean.TRUE.equals(guardada.getCuentaSst()));
        assertEquals(77L, guardada.getPlanEjercicioId());
        assertEquals(TiposActividad.EJERCICIO_DETECTADO, guardada.getTipo());
    }

    @Test
    void ejercicioFueraDeFranjaNoCuentaParaSstPeroSiGuardaEstadistica() {
        when(userRepo.existsById(1L)).thenReturn(true);
        when(ejercicioRepo.findById(10L)).thenReturn(Optional.of(ejercicio(10L)));
        when(pausaRepo.save(any(PausaRealizada.class))).thenAnswer(inv -> inv.getArgument(0));
        when(estadisticaRepo.findByUsuarioIdAndFecha(anyLong(), any())).thenReturn(null);
        when(planSemanalService.evaluarRegistroSst(eq(1L), eq(10L), any(LocalDateTime.class)))
                .thenReturn(PlanSemanalService.ResultadoSst.noCuenta());

        PausaRealizada guardada = service.registrar(new PausaRequest(1L, 10L, true, TiposActividad.EJERCICIO_DETECTADO));

        assertFalse(Boolean.TRUE.equals(guardada.getCuentaSst()));
        assertNull(guardada.getPlanEjercicioId());
        // práctica libre: sí suma estadísticas personales
        verify(estadisticaRepo).save(any(Estadistica.class));
    }

    @Test
    void ignoraHoraDelCliente_usarHoraServidorBogota() {
        when(userRepo.existsById(1L)).thenReturn(true);
        when(ejercicioRepo.findById(10L)).thenReturn(Optional.of(ejercicio(10L)));
        when(pausaRepo.save(any(PausaRealizada.class))).thenAnswer(inv -> inv.getArgument(0));
        when(planSemanalService.evaluarRegistroSst(eq(1L), eq(10L), any(LocalDateTime.class)))
                .thenReturn(PlanSemanalService.ResultadoSst.noCuenta());

        service.registrar(new PausaRequest(1L, 10L, true, TiposActividad.EJERCICIO_DETECTADO));

        ArgumentCaptor<LocalDateTime> fechaCaptor = ArgumentCaptor.forClass(LocalDateTime.class);
        verify(planSemanalService).evaluarRegistroSst(eq(1L), eq(10L), fechaCaptor.capture());
        LocalDateTime fechaUsada = fechaCaptor.getValue();
        assertNotNull(fechaUsada);
        // La fecha debe ser "ahora" del servidor (no nula / no una fecha arbitraria del cliente).
        // Solo verificamos que está cerca del presente (tolerancia 5 min).
        LocalDateTime ahora = LocalDateTime.now(java.time.ZoneId.of("America/Bogota"));
        assertTrue(java.time.Duration.between(fechaUsada, ahora).abs().toMinutes() < 5);
    }

    @Test
    void noCompletadaNoCuentaParaSst() {
        when(userRepo.existsById(1L)).thenReturn(true);
        when(ejercicioRepo.findById(10L)).thenReturn(Optional.of(ejercicio(10L)));
        when(pausaRepo.save(any(PausaRealizada.class))).thenAnswer(inv -> inv.getArgument(0));

        PausaRealizada guardada = service.registrar(new PausaRequest(1L, 10L, false, TiposActividad.EJERCICIO_DETECTADO));

        assertFalse(Boolean.TRUE.equals(guardada.getCuentaSst()));
        verify(planSemanalService, never()).evaluarRegistroSst(any(), any(), any());
        verify(estadisticaRepo, never()).save(any(Estadistica.class));
    }

    private Ejercicio ejercicio(Long id) {
        Ejercicio ejercicio = new Ejercicio();
        ejercicio.setId(id);
        ejercicio.setDuracion(5);
        return ejercicio;
    }
}
