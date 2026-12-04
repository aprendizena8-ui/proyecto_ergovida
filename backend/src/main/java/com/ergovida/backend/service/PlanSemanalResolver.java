package com.ergovida.backend.service;

import java.time.DayOfWeek;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.temporal.TemporalAdjusters;
import java.util.List;

import com.ergovida.backend.model.PlanSemanal;

/**
 * Reglas puras para decidir qué versión del plan aplica a una fecha.
 *
 * No depende de Spring ni de la base de datos, así que se puede probar de
 * forma aislada. Toda la app usa la zona America/Bogota para definir el día.
 */
public final class PlanSemanalResolver {

    public static final ZoneId ZONA_BOGOTA = ZoneId.of("America/Bogota");

    private PlanSemanalResolver() {
    }

    public static LocalDate hoyBogota() {
        return LocalDate.now(ZONA_BOGOTA);
    }

    public static LocalDate fechaBogota(Instant instante) {
        return instante == null ? null : instante.atZone(ZONA_BOGOTA).toLocalDate();
    }

    public static LocalDate fechaBogota(LocalDateTime fecha) {
        return fecha == null ? null : fecha.toLocalDate();
    }

    public static LocalDate lunesDe(LocalDate fecha) {
        if (fecha == null) {
            return null;
        }
        return fecha.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY));
    }

    public static int diaSemanaIso(LocalDate fecha) {
        return fecha == null ? 0 : fecha.getDayOfWeek().getValue();
    }

    /**
     * Devuelve la versión del plan vigente para {@code fecha}.
     *
     * <ul>
     *   <li>Una versión solo aplica si fue guardada antes o el mismo día.</li>
     *   <li>Una versión SEMANAL solo aplica desde el lunes de su semana.</li>
     *   <li>Si no hay una versión nueva, la última SEMANAL sigue aplicando.</li>
     *   <li>Ante empate gana la versión guardada más recientemente (id mayor).</li>
     * </ul>
     */
    public static PlanSemanal planParaFecha(List<PlanSemanal> planes, LocalDate fecha) {
        if (planes == null || planes.isEmpty() || fecha == null) {
            return null;
        }

        PlanSemanal elegido = null;
        LocalDate mejorVigencia = null;

        for (PlanSemanal plan : planes) {
            if (plan == null || Boolean.FALSE.equals(plan.getActivo())) {
                continue;
            }
            if (plan.getVigenteDesde() == null) {
                continue;
            }

            LocalDate vigencia = fechaBogota(plan.getVigenteDesde());
            if (vigencia.isAfter(fecha)) {
                continue;
            }

            if (plan.esSemanal()) {
                if (plan.getSemanaInicio() == null) {
                    continue;
                }
                // Un plan semanal creado para una semana futura no debe
                // afectar los días anteriores al lunes de esa semana.
                if (plan.getSemanaInicio().isAfter(fecha)) {
                    continue;
                }
            }

            if (elegido == null
                    || vigencia.isAfter(mejorVigencia)
                    || (vigencia.equals(mejorVigencia) && idMayor(plan, elegido))) {
                elegido = plan;
                mejorVigencia = vigencia;
            }
        }

        return elegido;
    }

    private static boolean idMayor(PlanSemanal candidato, PlanSemanal actual) {
        long idCandidato = candidato.getId() == null ? 0L : candidato.getId();
        long idActual = actual.getId() == null ? 0L : actual.getId();
        return idCandidato > idActual;
    }
}
