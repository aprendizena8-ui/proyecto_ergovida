package com.ergovida.backend.dto;

/**
 * Datos enviados desde Flutter al registrar una pausa activa.
 *
 * La hora/fecha del cliente NO se usa para decidir si cuenta para SST; el
 * servidor usa su propia hora en America/Bogota.
 */
public record PausaRequest(
        Long usuarioId,
        Long ejercicioId,
        Boolean completada,
        String tipo) {
}
