package com.ergovida.backend.dto;

import java.time.LocalDateTime;

public class UsuarioEstadisticaDTO {

    private Long id;
    private String nombre;
    private String correo;
    private String rol;
    private Boolean activo;
    private Long ejerciciosRealizados;
    private Boolean completo;
    private Long rutinasAdicionales;
    private LocalDateTime ultimaActividad;

    /** Meta y progreso del día según el plan semanal vigente. */
    private Long metaHoy;
    private Long realizadoHoy;
    private Boolean hayPlanHoy;

    public UsuarioEstadisticaDTO(
            Long id,
            String nombre,
            String correo,
            String rol,
            Boolean activo,
            Long ejerciciosRealizados,
            Boolean completo,
            LocalDateTime ultimaActividad) {
        this(id, nombre, correo, rol, activo, ejerciciosRealizados, completo, 0L, ultimaActividad);
    }

    public UsuarioEstadisticaDTO(
            Long id,
            String nombre,
            String correo,
            String rol,
            Boolean activo,
            Long ejerciciosRealizados,
            Boolean completo,
            Long rutinasAdicionales,
            LocalDateTime ultimaActividad) {
        this(id, nombre, correo, rol, activo, ejerciciosRealizados, completo,
                rutinasAdicionales, ultimaActividad, 0L, 0L, false);
    }

    public UsuarioEstadisticaDTO(
            Long id,
            String nombre,
            String correo,
            String rol,
            Boolean activo,
            Long ejerciciosRealizados,
            Boolean completo,
            Long rutinasAdicionales,
            LocalDateTime ultimaActividad,
            Long metaHoy,
            Long realizadoHoy,
            Boolean hayPlanHoy) {
        this.id = id;
        this.nombre = nombre;
        this.correo = correo;
        this.rol = rol;
        this.activo = activo;
        this.ejerciciosRealizados = ejerciciosRealizados;
        this.completo = completo;
        this.rutinasAdicionales = rutinasAdicionales == null ? 0L : rutinasAdicionales;
        this.ultimaActividad = ultimaActividad;
        this.metaHoy = metaHoy == null ? 0L : metaHoy;
        this.realizadoHoy = realizadoHoy == null ? 0L : realizadoHoy;
        this.hayPlanHoy = Boolean.TRUE.equals(hayPlanHoy);
    }

    public UsuarioEstadisticaDTO() {
    }

    public Long getId() {
        return id;
    }

    public String getNombre() {
        return nombre;
    }

    public String getCorreo() {
        return correo;
    }

    public String getRol() {
        return rol;
    }

    public Boolean getActivo() {
        return activo;
    }

    public Long getEjerciciosRealizados() {
        return ejerciciosRealizados;
    }

    public Boolean getCompleto() {
        return completo;
    }

    public Long getRutinasAdicionales() {
        return rutinasAdicionales;
    }

    public LocalDateTime getUltimaActividad() {
        return ultimaActividad;
    }

    public Long getMetaHoy() {
        return metaHoy;
    }

    public Long getRealizadoHoy() {
        return realizadoHoy;
    }

    public Boolean getHayPlanHoy() {
        return hayPlanHoy;
    }
}
