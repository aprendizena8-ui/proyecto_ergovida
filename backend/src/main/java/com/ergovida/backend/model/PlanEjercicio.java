package com.ergovida.backend.model;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import jakarta.persistence.UniqueConstraint;

/**
 * Ejercicio asignado a un día concreto dentro de una versión del plan.
 *
 * {@code diaSemana} usa el estándar ISO: 1 = lunes y 7 = domingo.
 * {@code cantidad} es la meta de repeticiones de ese ejercicio para el día.
 */
@Entity
@Table(
        name = "plan_ejercicios",
        uniqueConstraints = @UniqueConstraint(
                name = "plan_ejercicios_plan_dia_ejercicio_uk",
                columnNames = {"plan_id", "dia_semana", "ejercicio_id"}))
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

    public PlanEjercicio() {
    }

    public PlanEjercicio(Long planId, Integer diaSemana, Long ejercicioId, Integer cantidad, Integer orden) {
        this.planId = planId;
        this.diaSemana = diaSemana;
        this.ejercicioId = ejercicioId;
        this.cantidad = cantidad;
        this.orden = orden == null ? 0 : orden;
    }

    public Long getId() {
        return id;
    }

    public void setId(Long id) {
        this.id = id;
    }

    public Long getPlanId() {
        return planId;
    }

    public void setPlanId(Long planId) {
        this.planId = planId;
    }

    public Integer getDiaSemana() {
        return diaSemana;
    }

    public void setDiaSemana(Integer diaSemana) {
        this.diaSemana = diaSemana;
    }

    public Long getEjercicioId() {
        return ejercicioId;
    }

    public void setEjercicioId(Long ejercicioId) {
        this.ejercicioId = ejercicioId;
    }

    public Integer getCantidad() {
        return cantidad;
    }

    public void setCantidad(Integer cantidad) {
        this.cantidad = cantidad;
    }

    public Integer getOrden() {
        return orden;
    }

    public void setOrden(Integer orden) {
        this.orden = orden == null ? 0 : orden;
    }
}
