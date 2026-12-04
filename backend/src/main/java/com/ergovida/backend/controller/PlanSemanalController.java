package com.ergovida.backend.controller;

import java.time.LocalDate;
import java.time.format.DateTimeParseException;

import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.CrossOrigin;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import com.ergovida.backend.config.RoleGuard;
import com.ergovida.backend.dto.PlanDiaDTO;
import com.ergovida.backend.dto.PlanSemanalDTO;
import com.ergovida.backend.dto.PlanSemanalRequest;
import com.ergovida.backend.model.User;
import com.ergovida.backend.service.PlanSemanalResolver;
import com.ergovida.backend.service.PlanSemanalService;
import com.ergovida.backend.service.RoleService;

import jakarta.servlet.http.HttpServletRequest;

@RestController
@RequestMapping("/api/plan-semanal")
@CrossOrigin(origins = "*")
public class PlanSemanalController {

    private final PlanSemanalService planService;
    private final RoleGuard roleGuard;

    public PlanSemanalController(PlanSemanalService planService, RoleGuard roleGuard) {
        this.planService = planService;
        this.roleGuard = roleGuard;
    }

    /** Meta y progreso del día para el usuario autenticado. */
    @GetMapping("/actual")
    public PlanDiaDTO actual(
            @RequestParam(required = false) String fecha,
            HttpServletRequest request) {
        User usuario = roleGuard.requireUser(request);
        return planService.progresoDia(usuario.getId(), parsearFecha(fecha));
    }

    /** Plan completo para el editor de la líder SST. */
    @GetMapping("/editor")
    public PlanSemanalDTO editor(
            @RequestParam(required = false) String fecha,
            HttpServletRequest request) {
        roleGuard.requireRole(request, RoleService.LIDER_SST);
        return planService.planParaEditar(parsearFecha(fecha));
    }

    /** Meta y progreso de un usuario concreto, visto por la líder SST. */
    @GetMapping("/usuario/{usuarioId}")
    public PlanDiaDTO usuario(
            @PathVariable Long usuarioId,
            @RequestParam(required = false) String fecha,
            HttpServletRequest request) {
        roleGuard.requireRole(request, RoleService.LIDER_SST);
        return planService.progresoDia(usuarioId, parsearFecha(fecha));
    }

    /** Guarda una versión nueva del plan. Nunca modifica versiones anteriores. */
    @PostMapping
    public PlanSemanalDTO guardar(
            @RequestBody PlanSemanalRequest plan,
            HttpServletRequest request) {
        User lider = roleGuard.requireRole(request, RoleService.LIDER_SST);
        return planService.guardar(plan, lider.getId());
    }

    private LocalDate parsearFecha(String fecha) {
        if (fecha == null || fecha.isBlank()) {
            return PlanSemanalResolver.hoyBogota();
        }
        try {
            return LocalDate.parse(fecha.trim());
        } catch (DateTimeParseException error) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "La fecha debe tener formato yyyy-MM-dd");
        }
    }
}
