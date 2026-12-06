package com.ergovida.backend.service;

import com.ergovida.backend.dto.PausaRequest;
import com.ergovida.backend.model.*;
import com.ergovida.backend.repository.*;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZonedDateTime;

@Service
public class PausaService {
    private static final ZoneId ZONA_BOGOTA = ZoneId.of("America/Bogota");

    private final PausaRealizadaRepository pausaRepo;
    private final UserRepository userRepo;
    private final EjercicioRepository ejercicioRepo;
    private final EstadisticaRepository estadisticaRepo;
    private final PlanSemanalService planSemanalService;

    public PausaService(
            PausaRealizadaRepository pausaRepo,
            UserRepository userRepo,
            EjercicioRepository ejercicioRepo,
            EstadisticaRepository estadisticaRepo,
            PlanSemanalService planSemanalService) {
        this.pausaRepo = pausaRepo;
        this.userRepo = userRepo;
        this.ejercicioRepo = ejercicioRepo;
        this.estadisticaRepo = estadisticaRepo;
        this.planSemanalService = planSemanalService;
    }

    @Transactional
    public PausaRealizada registrar(PausaRequest request) {
        if (request == null) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Solicitud invÃƒÂ¡lida");
        }
        if (request.usuarioId() == null || request.usuarioId() <= 0) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "usuarioId es obligatorio");
        }
        if (request.ejercicioId() == null || request.ejercicioId() <= 0) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "ejercicioId es obligatorio");
        }
        if (!userRepo.existsById(request.usuarioId())) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Usuario no encontrado");
        }
        Ejercicio ejercicio = ejercicioRepo.findById(request.ejercicioId())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Ejercicio no encontrado"));

        String tipo = TiposActividad.normalizar(request.tipo());
        boolean completada = Boolean.TRUE.equals(request.completada());
        // La hora siempre la define el servidor en BogotÃƒÂ¡ (nunca el cliente).
        LocalDateTime ahoraBogota = ZonedDateTime.now(ZONA_BOGOTA).toLocalDateTime();

        boolean cuentaSst = false;
        Long planEjercicioId = null;
        if (completada && TiposActividad.esDetectado(tipo)) {
            PlanSemanalService.ResultadoSst resultado = planSemanalService
                    .evaluarRegistroSst(request.usuarioId(), request.ejercicioId(), ahoraBogota);
            cuentaSst = resultado.cuentaSst();
            planEjercicioId = resultado.planEjercicioId();
        }

        PausaRealizada pausa = new PausaRealizada();
        pausa.setUsuarioId(request.usuarioId());
        pausa.setEjercicioId(request.ejercicioId());
        pausa.setFecha(ahoraBogota);
        pausa.setCompletada(completada);
        pausa.setTipo(tipo);
        pausa.setCuentaSst(cuentaSst);
        pausa.setPlanEjercicioId(planEjercicioId);

        PausaRealizada guardada = pausaRepo.save(pausa);

        if (completada) {
            actualizarEstadisticas(request.usuarioId(), ahoraBogota.toLocalDate(), ejercicio.getDuracion());
        }

        return guardada;
    }

    private void actualizarEstadisticas(Long usuarioId, LocalDate fecha, Integer duracionEjercicio) {
        int minutos = duracionEjercicio != null ? duracionEjercicio : 1;
        java.util.Optional<Estadistica> existenteOpt = estadisticaRepo.findByUsuarioIdAndFecha(usuarioId, fecha); Estadistica existente = existenteOpt == null ? null : existenteOpt.orElse(null);
        if (existente != null) {
            existente.setPausasRealizadas((existente.getPausasRealizadas() == null ? 0 : existente.getPausasRealizadas()) + 1);
            existente.setMinutosActivos((existente.getMinutosActivos() == null ? 0 : existente.getMinutosActivos()) + minutos);
            estadisticaRepo.save(existente);
        } else {
            Estadistica nueva = new Estadistica();
            nueva.setUsuarioId(usuarioId);
            nueva.setPausasRealizadas(1);
            nueva.setMinutosActivos(minutos);
            nueva.setFecha(fecha);
            estadisticaRepo.save(nueva);
        }
    }
}
