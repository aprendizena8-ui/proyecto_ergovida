package com.ergovida.backend.service;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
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
import com.ergovida.backend.model.RecordatorioGlobal;
import com.ergovida.backend.model.TiposActividad;
import com.ergovida.backend.repository.EjercicioRepository;
import com.ergovida.backend.repository.PausaRealizadaRepository;
import com.ergovida.backend.repository.PlanEjercicioRepository;
import com.ergovida.backend.repository.PlanSemanalRepository;
import com.ergovida.backend.repository.RecordatorioGlobalRepository;

/**
 * Plan semanal global y cálculo de la meta diaria por franjas.
 *
 * Regla de SST (decidida por el servidor, zona America/Bogota):
 * - Una pausa cuenta para SST solo si es ejercicio detectado, completada y su
 *   fecha cae dentro de la franja [hora, hora + duracionMinutos) del día.
 * - Rutinas nunca cuentan para SST (sí para estadísticas/logros del usuario).
 * - Registros fuera de franja o después de vencer no cuentan para SST.
 */
@Service
public class PlanSemanalService {

    public static final int CANTIDAD_MINIMA = 1;
    public static final int CANTIDAD_MAXIMA = 1000;
    public static final int DURACION_FRANJA_DEFECTO = 60;
    public static final int DURACION_FRANJA_MIN = 5;
    public static final int DURACION_FRANJA_MAX = 480;

    public static final String ESTADO_PENDIENTE = "PENDIENTE";
    public static final String ESTADO_CUMPLIDO = "CUMPLIDO";
    public static final String ESTADO_NO_CUMPLIDO = "NO_CUMPLIDO";

    private final PlanSemanalRepository planRepository;
    private final PlanEjercicioRepository planEjercicioRepository;
    private final EjercicioRepository ejercicioRepository;
    private final PausaRealizadaRepository pausaRepository;
    private final RecordatorioGlobalRepository recordatorioRepository;

    public PlanSemanalService(
            PlanSemanalRepository planRepository,
            PlanEjercicioRepository planEjercicioRepository,
            EjercicioRepository ejercicioRepository,
            PausaRealizadaRepository pausaRepository,
            RecordatorioGlobalRepository recordatorioRepository) {
        this.planRepository = planRepository;
        this.planEjercicioRepository = planEjercicioRepository;
        this.ejercicioRepository = ejercicioRepository;
        this.pausaRepository = pausaRepository;
        this.recordatorioRepository = recordatorioRepository;
    }

    @Transactional(readOnly = true)
    public PlanDiaDTO progresoDia(Long usuarioId, LocalDate fecha) {
        LocalDate dia = fecha == null ? PlanSemanalResolver.hoyBogota() : fecha;
        LocalDateTime ahora = PlanSemanalResolver.ahoraBogota();
        PlanSemanal plan = planVigente(dia);
        List<PlanEjercicio> asignados = plan == null ? List.of() : planEjercicioRepository.findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(plan.getId());

        int diaIso = PlanSemanalResolver.diaSemanaIso(dia);
        List<PlanEjercicio> delDia = asignados.stream()
                .filter(item -> item.getDiaSemana() != null && item.getDiaSemana() == diaIso)
                .sorted(comparadorAsignacion())
                .toList();

        Map<Long, Ejercicio> catalogo = cargarCatalogo(delDia);
        List<PausaRealizada> pausasDia = pausasDelDia(usuarioId, dia);

        long rutinasHoy = pausasDia.stream()
                .filter(p -> Boolean.TRUE.equals(p.getCompletada()))
                .filter(p -> TiposActividad.esRutina(p.getTipo()))
                .count();

        List<PlanDiaDTO.FranjaDiaDTO> franjas = construirFranjas(delDia, catalogo, pausasDia, dia, ahora);

        // Lista plana (compatibilidad) en orden de franja.
        List<PlanDiaDTO.EjercicioDiaDTO> ejercicios = new ArrayList<>();
        int metaTotal = 0;
        int realizadoTotal = 0;
        for (PlanDiaDTO.FranjaDiaDTO franja : franjas) {
            ejercicios.addAll(franja.ejercicios());
            metaTotal += franja.metaTotal();
            realizadoTotal += franja.realizadoTotal();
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
                ejercicios,
                franjas);
    }

    @Transactional(readOnly = true)
    public List<PlanDiaDTO> progresoSemana(Long usuarioId, LocalDate fechaDentroDeSemana) {
        LocalDate referencia = fechaDentroDeSemana == null ? PlanSemanalResolver.hoyBogota() : fechaDentroDeSemana;
        LocalDate lunes = PlanSemanalResolver.lunesDe(referencia);
        List<PlanDiaDTO> dias = new ArrayList<>();
        for (int i = 0; i < 7; i++) {
            dias.add(progresoDia(usuarioId, lunes.plusDays(i)));
        }
        return dias;
    }

    /**
     * Resuelve si un registro cuenta para SST según el plan vigente del día.
     * Usa la hora del servidor (Bogotá) que llega en {@code pausa.fecha}.
     */
    @Transactional(readOnly = true)
    public ResultadoSst evaluarRegistroSst(Long usuarioId, Long ejercicioId, LocalDateTime fechaServidor) {
        if (usuarioId == null || ejercicioId == null || fechaServidor == null) {
            return ResultadoSst.noCuenta();
        }
        LocalDate dia = PlanSemanalResolver.fechaBogota(fechaServidor);
        LocalTime hora = fechaServidor.toLocalTime();
        PlanSemanal plan = planVigente(dia);
        if (plan == null) {
            return ResultadoSst.noCuenta();
        }
        int diaIso = PlanSemanalResolver.diaSemanaIso(dia);
        List<PlanEjercicio> candidatos = planEjercicioRepository
                .findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(plan.getId()).stream()
                .filter(item -> item.getDiaSemana() != null && item.getDiaSemana() == diaIso)
                .filter(item -> Objects.equals(item.getEjercicioId(), ejercicioId))
                .filter(item -> item.getHora() != null)
                .filter(item -> dentroDeFranja(hora, item.getHora(), duracion(item)))
                .sorted(comparadorAsignacion())
                .toList();

        if (candidatos.isEmpty()) {
            return ResultadoSst.noCuenta();
        }

        // Si hay varias franjas activas (no debería por validación), imputar a la
        // que aún no cumple su meta con los registros ya contados en esa franja.
        List<PausaRealizada> pausasDia = pausasDelDia(usuarioId, dia);
        for (PlanEjercicio asignacion : candidatos) {
            int yaContados = contarRealizadosEnAsignacion(pausasDia, asignacion);
            int meta = asignacion.getCantidad() == null ? 0 : asignacion.getCantidad();
            if (yaContados < meta) {
                return new ResultadoSst(true, asignacion.getId());
            }
        }
        // Todas las franjas candidatas ya cumplen meta: no cuenta para SST.
        return ResultadoSst.noCuenta();
    }

    @Transactional(readOnly = true)
    public PlanSemanalDTO planParaEditar(LocalDate fecha) {
        LocalDate dia = fecha == null ? PlanSemanalResolver.hoyBogota() : fecha;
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
        for (Ejercicio ejercicio : ejercicioRepository.findAllById(idsEjercicios(filas))) {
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
                    fila.getId(),
                    fila.getEjercicioId(),
                    nombres.getOrDefault(fila.getEjercicioId(), "Ejercicio"),
                    fila.getCantidad(),
                    fila.getOrden(),
                    fila.getHora() == null ? null : fila.getHora().toString(),
                    fila.getDuracionMinutos(),
                    fila.getRecordatorioGlobalId()));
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
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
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
                PlanEjercicio fila = new PlanEjercicio(plan.getId(), dia, item.ejercicioId(), item.cantidad(), orden);
                fila.setHora(parseHora(item.hora()));
                fila.setDuracionMinutos(normalizarDuracion(item.duracionMinutos()));
                fila.setRecordatorioGlobalId(item.recordatorioGlobalId());
                filas.add(fila);
            }
        }
        if (!filas.isEmpty()) {
            planEjercicioRepository.saveAll(filas);
        }

        LocalDate fechaEditor = semanaInicio == null ? PlanSemanalResolver.hoyBogota() : semanaInicio;
        return planParaEditar(fechaEditor);
    }

    private List<PlanDiaDTO.FranjaDiaDTO> construirFranjas(
            List<PlanEjercicio> delDia,
            Map<Long, Ejercicio> catalogo,
            List<PausaRealizada> pausasDia,
            LocalDate dia,
            LocalDateTime ahora) {

        Map<String, List<PlanEjercicio>> porHora = new LinkedHashMap<>();
        for (PlanEjercicio item : delDia) {
            if (item.getHora() == null) {
                continue;
            }
            porHora.computeIfAbsent(item.getHora().toString(), k -> new ArrayList<>()).add(item);
        }

        List<PlanDiaDTO.FranjaDiaDTO> franjas = new ArrayList<>();
        for (Map.Entry<String, List<PlanEjercicio>> entry : porHora.entrySet()) {
            LocalTime hora = LocalTime.parse(entry.getKey());
            int duracionMinutos = entry.getValue().stream().map(this::duracion).max(Integer::compareTo)
                    .orElse(DURACION_FRANJA_DEFECTO);
            LocalDateTime inicio = LocalDateTime.of(dia, hora);
            LocalDateTime fin = inicio.plusMinutes(duracionMinutos);

            boolean activa = !ahora.isBefore(inicio) && ahora.isBefore(fin);
            boolean vencida = !ahora.isBefore(fin);
            int segundosRestantes = activa ? (int) Math.max(0, java.time.Duration.between(ahora, fin).getSeconds()) : 0;

            List<PlanDiaDTO.EjercicioDiaDTO> ejercicios = new ArrayList<>();
            int metaTotal = 0;
            int realizadoTotal = 0;
            for (PlanEjercicio item : entry.getValue()) {
                int cantidad = item.getCantidad() == null ? 0 : item.getCantidad();
                int realizados = contarRealizadosEnAsignacion(pausasDia, item);
                int realizadoCap = Math.min(realizados, Math.max(cantidad, 0));
                Ejercicio ejercicio = catalogo.get(item.getEjercicioId());
                metaTotal += Math.max(cantidad, 0);
                realizadoTotal += realizadoCap;
                ejercicios.add(new PlanDiaDTO.EjercicioDiaDTO(
                        item.getId(),
                        item.getEjercicioId(),
                        ejercicio == null ? "Ejercicio" : ejercicio.getNombre(),
                        ejercicio == null ? null : ejercicio.getDescripcion(),
                        ejercicio == null ? null : ejercicio.getDuracion(),
                        ejercicio == null ? null : ejercicio.getCategoria(),
                        hora.toString(),
                        duracionMinutos,
                        cantidad,
                        realizadoCap,
                        cantidad > 0 && realizadoCap >= cantidad));
            }

            String estado;
            if (metaTotal > 0 && realizadoTotal >= metaTotal) {
                estado = ESTADO_CUMPLIDO;
            } else if (vencida) {
                estado = ESTADO_NO_CUMPLIDO;
            } else {
                estado = ESTADO_PENDIENTE;
            }

            franjas.add(new PlanDiaDTO.FranjaDiaDTO(
                    hora.toString(),
                    duracionMinutos,
                    estado,
                    segundosRestantes,
                    activa,
                    vencida,
                    metaTotal,
                    realizadoTotal,
                    ejercicios));
        }
        return franjas;
    }

    private int contarRealizadosEnAsignacion(List<PausaRealizada> pausasDia, PlanEjercicio asignacion) {
        if (asignacion == null || asignacion.getId() == null) return 0;
        int porId = 0;
        for (PausaRealizada pausa : pausasDia) {
            if (Boolean.TRUE.equals(pausa.getCuentaSst())
                    && Objects.equals(pausa.getPlanEjercicioId(), asignacion.getId())) {
                porId++;
            }
        }
        if (porId > 0) return porId;

        // Compatibilidad con registros históricos ya marcados cuenta_sst=true pero
        // sin plan_ejercicio_id: contarlos solo si caen dentro de la franja.
        int porFranja = 0;
        for (PausaRealizada pausa : pausasDia) {
            if (!Boolean.TRUE.equals(pausa.getCuentaSst())) continue;
            if (pausa.getPlanEjercicioId() != null) continue;
            if (!Objects.equals(pausa.getEjercicioId(), asignacion.getEjercicioId())) continue;
            LocalTime hora = pausa.getFecha() == null ? null : pausa.getFecha().toLocalTime();
            if (hora != null && asignacion.getHora() != null
                    && dentroDeFranja(hora, asignacion.getHora(), duracion(asignacion))) {
                porFranja++;
            }
        }
        return porFranja;
    }

    private boolean dentroDeFranja(LocalTime hora, LocalTime inicio, int duracionMinutos) {
        if (hora == null || inicio == null) return false;
        LocalTime fin = inicio.plusMinutes(Math.max(duracionMinutos, 0));
        return !hora.isBefore(inicio) && hora.isBefore(fin);
    }

    private int duracion(PlanEjercicio item) {
        Integer d = item.getDuracionMinutos();
        if (d == null || d < DURACION_FRANJA_MIN || d > DURACION_FRANJA_MAX) {
            return DURACION_FRANJA_DEFECTO;
        }
        return d;
    }

    private List<PausaRealizada> pausasDelDia(Long usuarioId, LocalDate dia) {
        if (usuarioId == null || usuarioId <= 0) return List.of();
        List<PausaRealizada> resultado = new ArrayList<>();
        for (PausaRealizada pausa : pausaRepository.findByUsuarioId(usuarioId)) {
            if (!Boolean.TRUE.equals(pausa.getCompletada())) continue;
            if (!dia.equals(PlanSemanalResolver.fechaBogota(pausa.getFecha()))) continue;
            resultado.add(pausa);
        }
        return resultado;
    }

    private Map<Long, Ejercicio> cargarCatalogo(List<PlanEjercicio> delDia) {
        Set<Long> ids = new HashSet<>();
        for (PlanEjercicio item : delDia) {
            if (item.getEjercicioId() != null) ids.add(item.getEjercicioId());
        }
        Map<Long, Ejercicio> catalogo = new HashMap<>();
        for (Ejercicio ejercicio : ejercicioRepository.findAllById(ids)) {
            catalogo.put(ejercicio.getId(), ejercicio);
        }
        return catalogo;
    }

    private Comparator<PlanEjercicio> comparadorAsignacion() {
        return Comparator
                .comparing((PlanEjercicio item) -> item.getHora() == null ? LocalTime.MIDNIGHT : item.getHora())
                .thenComparing(item -> item.getOrden() == null ? 0 : item.getOrden())
                .thenComparing(item -> item.getId() == null ? Long.MAX_VALUE : item.getId());
    }

    private PlanSemanal planVigente(LocalDate fecha) {
        List<PlanSemanal> planes = planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc();
        return PlanSemanalResolver.planParaFecha(planes, fecha);
    }

    private PlanSemanal planDeSemana(LocalDate fecha) {
        LocalDate semana = PlanSemanalResolver.lunesDe(fecha);
        if (semana == null) return null;
        PlanSemanal elegido = null;
        for (PlanSemanal plan : planRepository.findByActivoTrueOrderByVigenteDesdeDescIdDesc()) {
            if (plan == null || Boolean.FALSE.equals(plan.getActivo()) || !plan.esSemanal()
                    || plan.getSemanaInicio() == null || !semana.equals(plan.getSemanaInicio())) {
                continue;
            }
            if (elegido == null || (plan.getId() != null && plan.getId() > (elegido.getId() == null ? 0L : elegido.getId()))) {
                elegido = plan;
            }
        }
        return elegido;
    }

    private Map<Integer, List<PlanSemanalRequest.EjercicioRequest>> validarDias(List<PlanSemanalRequest.DiaRequest> dias) {
        Map<Integer, List<PlanSemanalRequest.EjercicioRequest>> resultado = new LinkedHashMap<>();
        if (dias == null) return resultado;

        Set<Long> ejerciciosValidos = new HashSet<>();
        for (Ejercicio ejercicio : ejercicioRepository.findAll()) {
            ejerciciosValidos.add(ejercicio.getId());
        }

        for (PlanSemanalRequest.DiaRequest dia : dias) {
            if (dia == null || dia.diaSemana() == null || dia.diaSemana() < 1 || dia.diaSemana() > 7) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                        "diaSemana debe estar entre 1 (lunes) y 7 (domingo)");
            }
            if (resultado.containsKey(dia.diaSemana())) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                        "El día " + dia.diaSemana() + " está repetido");
            }

            List<PlanSemanalRequest.EjercicioRequest> ejercicios = dia.ejercicios() == null ? List.of() : dia.ejercicios();
            Set<String> claves = new HashSet<>();
            Map<LocalTime, Integer> franjasPorHora = new LinkedHashMap<>();

            for (PlanSemanalRequest.EjercicioRequest item : ejercicios) {
                if (item == null || item.ejercicioId() == null) {
                    throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                            "Cada ejercicio asignado necesita ejercicioId");
                }
                if (!ejerciciosValidos.contains(item.ejercicioId())) {
                    throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                            "El ejercicio " + item.ejercicioId() + " no existe");
                }
                if (item.cantidad() == null || item.cantidad() < CANTIDAD_MINIMA || item.cantidad() > CANTIDAD_MAXIMA) {
                    throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                            "La cantidad debe estar entre " + CANTIDAD_MINIMA + " y " + CANTIDAD_MAXIMA);
                }
                LocalTime hora = parseHoraObligatoria(item.hora(), dia.diaSemana());
                int duracion = normalizarDuracion(item.duracionMinutos());
                String clave = hora + "|" + item.ejercicioId();
                if (!claves.add(clave)) {
                    throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                            "El ejercicio " + item.ejercicioId() + " está repetido en la franja " + hora
                                    + " del día " + dia.diaSemana());
                }
                franjasPorHora.merge(hora, duracion, Math::max);
            }

            // Validar solapamiento de franjas del día. La franja se identifica
            // por su hora de inicio y usa la mayor duración del grupo, igual
            // que construirFranjas(); de lo contrario dos ejercicios de la
            // misma franja con duraciones distintas se marcarían como solape.
            List<LocalTime[]> franjas = new ArrayList<>();
            for (Map.Entry<LocalTime, Integer> entry : franjasPorHora.entrySet()) {
                LocalTime inicio = entry.getKey();
                franjas.add(new LocalTime[] { inicio, inicio.plusMinutes(entry.getValue()) });
            }
            franjas.sort(Comparator.comparing(a -> a[0]));
            for (int i = 1; i < franjas.size(); i++) {
                LocalTime finAnterior = franjas.get(i - 1)[1];
                LocalTime inicioActual = franjas.get(i)[0];
                if (inicioActual.isBefore(finAnterior)) {
                    throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                            "Las franjas del día " + dia.diaSemana() + " no deben solaparse.");
                }
            }

            validarHorasContraRecordatorios(dia.diaSemana(), ejercicios);
            resultado.put(dia.diaSemana(), ejercicios);
        }
        return resultado;
    }

    private void validarHorasContraRecordatorios(int diaSemana, List<PlanSemanalRequest.EjercicioRequest> ejercicios) {
        // Recopilar horas activas de recordatorios que aplican a este día.
        List<RecordatorioGlobal> recordatorios = recordatorioRepository.findByActivoTrueOrderByHoraAsc();
        Set<String> horasActivas = new HashSet<>();
        Map<String, Long> idPorHora = new HashMap<>();
        for (RecordatorioGlobal r : recordatorios) {
            if (r.getHora() == null) continue;
            if (!aplicaAlDia(r.getDiasSemana(), diaSemana)) continue;
            String h = r.getHora().withSecond(0).withNano(0).toString();
            // Normalizar a HH:mm
            h = LocalTime.parse(h).toString();
            horasActivas.add(h);
            idPorHora.put(h, r.getId());
        }

        for (PlanSemanalRequest.EjercicioRequest item : ejercicios) {
            LocalTime hora = parseHoraObligatoria(item.hora(), diaSemana);
            String h = hora.toString();
            if (horasActivas.isEmpty()) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                        "El día " + nombreDia(diaSemana) + " no tiene recordatorios activos. Crea un recordatorio antes de asignar ejercicios.");
            }
            if (!horasActivas.contains(h)) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                        "La hora " + h + " del día " + nombreDia(diaSemana)
                                + " no coincide con un recordatorio global activo de ese día. Selecciona una hora válida o crea el recordatorio.");
            }
        }
    }

    private boolean aplicaAlDia(String diasSemana, int diaIso) {
        if (diasSemana == null || diasSemana.isBlank()) return true; // convención: todos
        for (String parte : diasSemana.split(",")) {
            try {
                if (Integer.parseInt(parte.trim()) == diaIso) return true;
            } catch (NumberFormatException ignored) {
                // ignorar
            }
        }
        return false;
    }

    private String nombreDia(int diaIso) {
        return switch (diaIso) {
            case 1 -> "lunes";
            case 2 -> "martes";
            case 3 -> "miércoles";
            case 4 -> "jueves";
            case 5 -> "viernes";
            case 6 -> "sábado";
            case 7 -> "domingo";
            default -> "día " + diaIso;
        };
    }

    private LocalTime parseHora(String hora) {
        if (hora == null || hora.isBlank()) return null;
        try {
            return LocalTime.parse(hora.trim().length() == 5 ? hora.trim() : hora.trim().substring(0, 5));
        } catch (Exception e) {
            return null;
        }
    }

    private LocalTime parseHoraObligatoria(String hora, int diaSemana) {
        LocalTime parsed = parseHora(hora);
        if (parsed == null) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    "Cada ejercicio del día " + diaSemana + " debe tener una hora de franja válida (HH:mm).");
        }
        return parsed.withSecond(0).withNano(0);
    }

    private int normalizarDuracion(Integer duracionMinutos) {
        if (duracionMinutos == null) return DURACION_FRANJA_DEFECTO;
        if (duracionMinutos < DURACION_FRANJA_MIN || duracionMinutos > DURACION_FRANJA_MAX) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    "La duración de la franja debe estar entre " + DURACION_FRANJA_MIN + " y " + DURACION_FRANJA_MAX + " minutos.");
        }
        return duracionMinutos;
    }

    private List<Long> idsEjercicios(List<PlanEjercicio> filas) {
        List<Long> ids = new ArrayList<>();
        for (PlanEjercicio fila : filas) {
            if (fila.getEjercicioId() != null) ids.add(fila.getEjercicioId());
        }
        return ids;
    }

    private String normalizarModo(String modo) {
        String valor = modo == null ? "" : modo.trim().toUpperCase();
        if (PlanSemanal.MODO_FIJO.equals(valor) || PlanSemanal.MODO_SEMANAL.equals(valor)) {
            return valor;
        }
        throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "modo debe ser FIJO o SEMANAL");
    }

    private PlanSemanalDTO planVacio() {
        List<PlanSemanalDTO.DiaDTO> dias = new ArrayList<>();
        for (int i = 1; i <= 7; i++) {
            dias.add(new PlanSemanalDTO.DiaDTO(i, List.of()));
        }
        return new PlanSemanalDTO(null, null, null, null, dias);
    }

    public record ResultadoSst(boolean cuentaSst, Long planEjercicioId) {
        public static ResultadoSst noCuenta() {
            return new ResultadoSst(false, null);
        }
    }
}
