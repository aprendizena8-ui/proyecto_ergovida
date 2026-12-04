package com.ergovida.backend.model;

import java.time.Instant;
import java.time.LocalDate;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.PrePersist;
import jakarta.persistence.PreUpdate;
import jakarta.persistence.Table;

/**
 * Versión del plan semanal que el Líder SST define para todos los usuarios.
 *
 * Cada guardado crea una versión nueva con {@code vigenteDesde}; así los
 * cambios aplican desde ese momento hacia adelante y nunca reescriben el
 * historial de días anteriores.
 */
@Entity
@Table(name = "planes_semanales")
public class PlanSemanal {

    public static final String MODO_FIJO = "FIJO";
    public static final String MODO_SEMANAL = "SEMANAL";

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    /** FIJO (se repite todas las semanas) o SEMANAL (una semana concreta). */
    @Column(nullable = false, length = 16)
    private String modo;

    /** Lunes de la semana para el modo SEMANAL; null en modo FIJO. */
    @Column(name = "semana_inicio")
    private LocalDate semanaInicio;

    @Column(name = "vigente_desde", nullable = false)
    private Instant vigenteDesde;

    @Column(nullable = false)
    private Boolean activo = true;

    @Column(name = "creado_por")
    private Long creadoPor;

    @Column(name = "creado_en", nullable = false)
    private Instant creadoEn;

    @Column(name = "actualizado_en", nullable = false)
    private Instant actualizadoEn;

    public PlanSemanal() {
    }

    @PrePersist
    void antesDeCrear() {
        Instant ahora = Instant.now();
        if (vigenteDesde == null) {
            vigenteDesde = ahora;
        }
        if (creadoEn == null) {
            creadoEn = ahora;
        }
        if (actualizadoEn == null) {
            actualizadoEn = ahora;
        }
        if (activo == null) {
            activo = true;
        }
    }

    @PreUpdate
    void antesDeActualizar() {
        actualizadoEn = Instant.now();
    }

    public boolean esSemanal() {
        return MODO_SEMANAL.equalsIgnoreCase(modo);
    }

    public boolean esFijo() {
        return MODO_FIJO.equalsIgnoreCase(modo);
    }

    public Long getId() {
        return id;
    }

    public void setId(Long id) {
        this.id = id;
    }

    public String getModo() {
        return modo;
    }

    public void setModo(String modo) {
        this.modo = modo == null ? null : modo.trim().toUpperCase();
    }

    public LocalDate getSemanaInicio() {
        return semanaInicio;
    }

    public void setSemanaInicio(LocalDate semanaInicio) {
        this.semanaInicio = semanaInicio;
    }

    public Instant getVigenteDesde() {
        return vigenteDesde;
    }

    public void setVigenteDesde(Instant vigenteDesde) {
        this.vigenteDesde = vigenteDesde;
    }

    public Boolean getActivo() {
        return activo;
    }

    public void setActivo(Boolean activo) {
        this.activo = activo;
    }

    public Long getCreadoPor() {
        return creadoPor;
    }

    public void setCreadoPor(Long creadoPor) {
        this.creadoPor = creadoPor;
    }

    public Instant getCreadoEn() {
        return creadoEn;
    }

    public void setCreadoEn(Instant creadoEn) {
        this.creadoEn = creadoEn;
    }

    public Instant getActualizadoEn() {
        return actualizadoEn;
    }

    public void setActualizadoEn(Instant actualizadoEn) {
        this.actualizadoEn = actualizadoEn;
    }
}
