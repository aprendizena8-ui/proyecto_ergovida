package com.ergovida.backend.model;

import jakarta.persistence.*;
import java.time.LocalDateTime;

@Entity
@Table(name = "pausas_realizadas")
public class PausaRealizada {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "usuario_id")
    private Long usuarioId;

    @Column(name = "ejercicio_id")
    private Long ejercicioId;

    private LocalDateTime fecha;

    private Boolean completada;

    /** Tipo explícito de actividad: ejercicio_detectado o rutina_adicional. */
    @Column(name = "tipo", length = 32)
    private String tipo = TiposActividad.EJERCICIO_DETECTADO;

    /**
     * Si este registro contó para el seguimiento SST. Solo true cuando fue un
     * ejercicio detectado, completado y dentro de la franja asignada por el plan.
     */
    @Column(name = "cuenta_sst", nullable = false)
    private Boolean cuentaSst = false;

    /** Asignación del plan (plan_ejercicios) a la que se imputó; null en práctica libre. */
    @Column(name = "plan_ejercicio_id")
    private Long planEjercicioId;

    public PausaRealizada() {}

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }

    public Long getUsuarioId() { return usuarioId; }
    public void setUsuarioId(Long usuarioId) { this.usuarioId = usuarioId; }

    public Long getEjercicioId() { return ejercicioId; }
    public void setEjercicioId(Long ejercicioId) { this.ejercicioId = ejercicioId; }

    public LocalDateTime getFecha() { return fecha; }
    public void setFecha(LocalDateTime fecha) { this.fecha = fecha; }

    public Boolean getCompletada() { return completada; }
    public void setCompletada(Boolean completada) { this.completada = completada; }

    public String getTipo() { return tipo; }
    public void setTipo(String tipo) { this.tipo = tipo; }

    public Boolean getCuentaSst() { return cuentaSst; }
    public void setCuentaSst(Boolean cuentaSst) { this.cuentaSst = cuentaSst; }

    public Long getPlanEjercicioId() { return planEjercicioId; }
    public void setPlanEjercicioId(Long planEjercicioId) { this.planEjercicioId = planEjercicioId; }
}
