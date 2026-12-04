package com.ergovida.backend.service;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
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

/**
 * Plan semanal global y cálculo de la meta diaria de cada usuario.
 *
 * Toda la lógica de "qué aplica hoy" y "cuántos van" vive aquí, no en Flutter,
 * para que la vista del usuario y la del Líder SST siempre coincidan.
 */
@Service
public class PlanSemanalService {

    private static final int CANTIDAD_MINIMA = 1;
    private static final int CANTIDAD_MAXIMA = 1000;

    private final PlanSemanalRepository planRepository;
    private final PlanEjercicioRepository planEjercicioRepository;
    private final EjercicioRepository ejercicioRepository;
    private final PausaRealizadaRepository pausaRepository;

    public PlanSemanalService(
            PlanSemanalRepository planRepository,
            PlanEjercicioRepository planEjercicioRepository,
            EjercicioRepository ejercicioRepository,
            PausaRealizadaRepository pausaRepository) {
        this.planRepository = planRepository;
        this.planEjercicioRepository = planEjercicioRepository;
        this.ejercicioRepository = ejercicioRepository;
        this.pausaRepository = pausaRepository;
    }

    @Transactional(readOnly = true)
    public PlanDiaDTO progresoDia(Long usuarioId, LocalDate fecha) {
        LocalDate dia = fecha == null ? PlanSemanalResolver.hoyBogota() : fecha;
        PlanSemanal plan = planVigente(dia);
        List<PlanEjercicio> asignados = plan == null
                ? List.of()
                : planEjercicioRepository.findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(plan.getId());

        int diaIso = PlanSemanalResolver.diaSemanaIso(dia);
        List<PlanEjercicio> delDia = asignados.stream()
                .filter(item -> item.getDiaSemana() != null && item.getDiaSemana() == diaIso)
                .sorted(Comparator
                        .comparing((PlanEjercicio item) -> item.getOrden() == null ? 0 : item.getOrden())
                        .thenComparing(item -> item.getId() == null ? 0L : item.getId()))
                .toList();

        Set<Long> ids = new HashSet<>();
        for (PlanEjercicio item : delDia) {
            if (item.getEjercicioId() != null) {
                ids.add(item.getEjercicioId());
            }
        }

        Map<Long, Ejercicio> catalogo = new HashMap<>();
        for (Ejercicio ejercicio : ejercicioRepository.findAllById(ids)) {
            catalogo.put(ejercicio.getId(), ejercicio);
        }

        Map<Long, Integer> realizados = new HashMap<>();
        long rutinasHoy = 0;
        if (usuarioId != null && usuarioId > 0) {
            for (PausaRealizada pausa : pausaRepository.findByUsuarioId(usuarioId)) {
                if (!Boolean.TRUE.equals(pausa.getCompletada())) {
                    continue;
                }
                if (!dia.equals(PlanSemanalResolver.fechaBogota(pausa.getFecha()))) {
                    continue;
                }
                if (TiposActividad.esRutina(pausa.getTipo())) {
                    rutinasHoy++;
                    continue;
                }
                if (!TiposActividad.esDetectado(pausa.getTipo()) || pausa.getEjercicioId() == null) {
                    continue;
                }
                realizados.merge(pausa.getEjercicioId(), 1, Integer::sum);
            }
        }

        List<PlanDiaDTO.EjercicioDiaDTO> ejercicios = new ArrayList<>();
        int metaTotal = 0;
        int realizadoTotal = 0;

        for (PlanEjercicio item : delDia) {
            Long ejercicioId = item.getEjercicioId();
            int cantidad = item.getCantidad() == null ? 0 : item.getCantidad();
            int realizadosEjercicio = Math.min(
                    realizados.getOrDefault(ejercicioId, 0),
                    Math.max(cantidad, 0));
            Ejercicio ejercicio = catalogo.get(ejercicioId);

            metaTotal += Math.max(cantidad, 0);
            realizadoTotal += realizadosEjercicio;
            ejercicios.add(new PlanDiaDTO.EjercicioDiaDTO(
                    ejercicioId,
                    ejercicio == null ? "Ejercicio" : ejercicio.getNombre(),
                    ejercicio == null ? null : ejercicio.getDescripcion(),
                    ejercicio == null ? null : ejercicio.getDuracion(),
                    ejercicio == null ? null : ejercicio.getCategoria(),
                    cantidad,
                    realizadosEjercicio,
                    cantidad > 0 && realizadosEjercicio >= cantidad));
        }

        boolean hayPlan = plan != null && !ejercicios.isEmpty();
        boolean completo = metaTotal > 0 && realizadoTotal >= metaTotal;

        return new PlanDiaDTO(
                dia.toString(),
                diaIso,
                hayPlan,
                plan == null ? null : plan.getId(),
                plan == null ? null : plan.getModo(),
                plan == null || plan.getSemanaInicio() == null ? null : plan.getSemanaInicio().toString(),
                metaTotal,
                realizadoTotal,
                completo,
                rutinasHoy,
                ejercicios);
    }

    @Transactional(readOnly = true)
    public PlanSemanalDTO planParaEditar(LocalDate fecha) {
        LocalDate dia = fecha == null ? PlanSemanalResolver.hoyBogota() : fecha;
        // El editor busca la versión guardada para esa semana concreta. Si no
        // existe, muestra el último plan vigente (que es el que se hereda).
        PlanSemanal plan = planDeSemana(dia);
        if (plan == null) {
            plan = planVigente(dia);
        }

        if (plan == null) {
            return planVacio();
        }

        List<PlanEjercicio> filas = planEjercicioRepository
                .findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(plan.getId());
        Map<Long, String> nombres = new HashMap<>();
        List<Long> ids = filas.stream()
                .map(PlanEjercicio::getEjercicioId)
                .filter(id -> id != null)
                .distinct()
                .toList();
        for (Ejercicio ejercicio : ejercicioRepository.findAllById(ids)) {
            nombres.put(ejercicio.getId(), ejercicio.getNombre());
        }

        Map<Integer, List<PlanSemanalDTO.EjercicioDTO>> porDia = new LinkedHashMap<>();
        for (int i = 1; i <= 7; i++) {
            porDia.put(i, new ArrayList<>());
        }
        for (PlanEjercicio fila : filas) {
            if (fila.getDiaSemana() == null || !porDia.containsKey(fila.getDiaSemana())) {
                continue;
            }
            porDia.get(fila.getDiaSemana()).add(new PlanSemanalDTO.EjercicioDTO(
                    fila.getEjercicioId(),
                    nombres.getOrDefault(fila.getEjercicioId(), "Ejercicio"),
                    fila.getCantidad(),
                    fila.getOrden()));
        }

        List<PlanSemanalDTO.DiaDTO> dias = new ArrayList<>();
        for (int i = 1; i <= 7; i++) {
            dias.add(new PlanSemanalDTO.DiaDTO(i, porDia.get(i)));
        }

        return new PlanSemanalDTO(
                plan.getId(),
                plan.getModo(),
                plan.getSemanaInicio() == null ? null : plan.getSemanaInicio().toString(),
                plan.getVigenteDesde() == null ? null : plan.getVigenteDesde().toString(),
                dias);
    }

    @Transactional
    public PlanSemanalDTO guardar(PlanSemanalRequest request, Long liderId) {
        if (request == null) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "El plan es obligatorio");
        }

        String modo = normalizarModo(request.modo());
        LocalDate semanaInicio = null;
        if (PlanSemanal.MODO_SEMANAL.equals(modo)) {
            if (request.semanaInicio() == null) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "semanaInicio es obligatorio en el modo semanal");
            }
            semanaInicio = PlanSemanalResolver.lunesDe(request.semanaInicio());
        }

        Map<Integer, List<PlanSemanalRequest.EjercicioRequest>> dias = validarDias(request.dias());

        PlanSemanal plan = new PlanSemanal();
        plan.setModo(modo);
        plan.setSemanaInicio(semanaInicio);
        plan.setVigenteDesde(java.time.Instant.now());
        plan.setActivo(true);
        plan.setCreadoPor(liderId);
        plan = planRepository.save(plan);

        List<PlanEjercicio> filas = new ArrayList<>();
        for (int dia = 1; dia <= 7; dia++) {
            List<PlanSemanalRequest.EjercicioRequest> ejercicios = dias.getOrDefault(dia, List.of());
            for (int orden = 0; orden < ejercicios.size(); orden++) {
                PlanSemanalRequest.EjercicioRequest item = ejercicios.get(orden);
                filas.add(new PlanEjercicio(
                        plan.getId(),
                        dia,
                        item.ejercicioId(),
                        item.cantidad(),
                        orden));
            }
        }
        if (!filas.isEmpty()) {
            planEjercicioRepository.saveAll(filas);
        }

        LocalDate fechaEditor = semanaInicio == null ? PlanSemanalResolver.hoyBogota() : semanaInicio;
        return planParaEditar(fechaEditor);
    }

    private PlanSemanal planVigente(LocalDate fecha) {
        List<PlanSemanal> planes = planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc();
        return PlanSemanalResolver.planParaFecha(planes, fecha);
    }

    /**
     * Última versión SEMANAL guardada para el lunes indicado. Se usa en el
     * editor para que al guardar una semana (incluida la actual o una pasada)
     * se muestre exactamente esa versión y no la anterior.
     */
    private PlanSemanal planDeSemana(LocalDate fecha) {
        LocalDate semana = PlanSemanalResolver.lunesDe(fecha);
        if (semana == null) {
            return null;
        }
        PlanSemanal elegido = null;
        for (PlanSemanal plan : planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc()) {
            if (plan == null
                    || Boolean.FALSE.equals(plan.getActivo())
                    || !plan.esSemanal()
                    || plan.getSemanaInicio() == null
                    || !semana.equals(plan.getSemanaInicio())) {
                continue;
            }
            if (elegido == null || idMayor(plan, elegido)) {
                elegido = plan;
            }
        }
        return elegido;
    }

    private boolean idMayor(PlanSemanal candidato, PlanSemanal actual) {
        long idCandidato = candidato.getId() == null ? 0L : candidato.getId();
        long idActual = actual.getId() == null ? 0L : actual.getId();
        return idCandidato > idActual;
    }

    private Map<Integer, List<PlanSemanalRequest.EjercicioRequest>> validarDias(
            List<PlanSemanalRequest.DiaRequest> dias) {
        Map<Integer, List<PlanSemanalRequest.EjercicioRequest>> resultado = new LinkedHashMap<>();
        if (dias == null) {
            return resultado;
        }

        Set<Long> ejerciciosValidos = new HashSet<>();
        for (Ejercicio ejercicio : ejercicioRepository.findAll()) {
            ejerciciosValidos.add(ejercicio.getId());
        }

        for (PlanSemanalRequest.DiaRequest dia : dias) {
            if (dia == null || dia.diaSemana() == null
                    || dia.diaSemana() < 1 || dia.diaSemana() > 7) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "diaSemana debe estar entre 1 (lunes) y 7 (domingo)");
            }
            if (resultado.containsKey(dia.diaSemana())) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "El día " + dia.diaSemana() + " está repetido");
            }

            List<PlanSemanalRequest.EjercicioRequest> ejercicios =
                    dia.ejercicios() == null ? new ArrayList<>() : dia.ejercicios();
            Set<Long> idsDelDia = new HashSet<>();

            for (PlanSemanalRequest.EjercicioRequest item : ejercicios) {
                if (item == null || item.ejercicioId() == null) {
                    throw new ResponseStatusException(
                            HttpStatus.BAD_REQUEST,
                            "Cada ejercicio asignado necesita ejercicioId");
                }
                if (!ejerciciosValidos.contains(item.ejercicioId())) {
                    throw new ResponseStatusException(
                            HttpStatus.BAD_REQUEST,
                            "El ejercicio " + item.ejercicioId() + " no existe");
                }
                if (item.cantidad() == null
                        || item.cantidad() < CANTIDAD_MINIMA
                        || item.cantidad() > CANTIDAD_MAXIMA) {
                    throw new ResponseStatusException(
                            HttpStatus.BAD_REQUEST,
                            "La cantidad debe estar entre " + CANTIDAD_MINIMA
                                    + " y " + CANTIDAD_MAXIMA);
                }
                if (!idsDelDia.add(item.ejercicioId())) {
                    throw new ResponseStatusException(
                            HttpStatus.BAD_REQUEST,
                            "El ejercicio " + item.ejercicioId() + " está repetido en el día "
                                    + dia.diaSemana());
                }
            }

            resultado.put(dia.diaSemana(), ejercicios);
        }
        return resultado;
    }

    private String normalizarModo(String modo) {
        String valor = modo == null ? "" : modo.trim().toUpperCase();
        if (PlanSemanal.MODO_FIJO.equals(valor) || PlanSemanal.MODO_SEMANAL.equals(valor)) {
            return valor;
        }
        throw new ResponseStatusException(
                HttpStatus.BAD_REQUEST,
                "modo debe ser FIJO o SEMANAL");
    }

    private PlanSemanalDTO planVacio() {
        List<PlanSemanalDTO.DiaDTO> dias = new ArrayList<>();
        for (int i = 1; i <= 7; i++) {
            dias.add(new PlanSemanalDTO.DiaDTO(i, List.of()));
        }
        return new PlanSemanalDTO(null, null, null, null, dias);
    }
}
