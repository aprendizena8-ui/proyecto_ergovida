from pathlib import Path
p = Path('backend/src/main/java/com/ergovida/backend/model/PlanEjercicio.java')
p.write_text(r'''package com.ergovida.backend.model;

import java.time.LocalTime;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/**
 * Ejercicio asignado a un dia y a una franja horaria dentro de una version del plan.
 *
 * {@code diaSemana} usa el estandar ISO: 1 = lunes y 7 = domingo.
 * {@code hora} es la hora del recordatorio global al que pertenece la franja.
 * {@code cantidad} es la meta de repeticiones de ese ejercicio para esa franja.
 */
@Entity
@Table(name = "plan_ejercicios")
public class PlanEjercicio {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "plan_id", nullable = false)
    private Long planId;

    @Column(name = "dia_semana", nullable = false)
    private Integer diaSemana;

    @Column(name = "ejercicio_id", nullable = false)
    private Long ejercicioId;

    @Column(nullable = false)
    private Integer cantidad;

    @Column(nullable = false)
    private Integer orden = 0;

    /** Hora de inicio de la franja (viene del recordatorio global). */
    @Column(name = "hora")
    private LocalTime hora;

    /** Duración de la franja en minutos (configurable; por defecto 60). */
    @Column(name = "duracion_minutos", nullable = false)
    private Integer duracionMinutos = 60;

    /** Recordatorio global al que pertenece esta franja (opcional, trazabilidad). */
    @Column(name = "recordatorio_global_id")
    private Long recordatorioGlobalId;

    public PlanEjercicio() {
    }

    public PlanEjercicio(Long planId, Integer diaSemana, Long ejercicioId, Integer cantidad, Integer orden) {
        this.planId = planId;
        this.diaSemana = diaSemana;
        this.ejercicioId = ejercicioId;
        this.cantidad = cantidad;
        this.orden = orden == null ? 0 : orden;
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }
    public Long getPlanId() { return planId; }
    public void setPlanId(Long planId) { this.planId = planId; }
    public Integer getDiaSemana() { return diaSemana; }
    public void setDiaSemana(Integer diaSemana) { this.diaSemana = diaSemana; }
    public Long getEjercicioId() { return ejercicioId; }
    public void setEjercicioId(Long ejercicioId) { this.ejercicioId = ejercicioId; }
    public Integer getCantidad() { return cantidad; }
    public void setCantidad(Integer cantidad) { this.cantidad = cantidad; }
    public Integer getOrden() { return orden; }
    public void setOrden(Integer orden) { this.orden = orden == null ? 0 : orden; }
    public LocalTime getHora() { return hora; }
    public void setHora(LocalTime hora) { this.hora = hora; }
    public Integer getDuracionMinutos() { return duracionMinutos; }
    public void setDuracionMinutos(Integer duracionMinutos) { this.duracionMinutos = duracionMinutos; }
    public Long getRecordatorioGlobalId() { return recordatorioGlobalId; }
    public void setRecordatorioGlobalId(Long recordatorioGlobalId) { this.recordatorioGlobalId = recordatorioGlobalId; }
}
''', encoding='utf-8')
print('ok')
