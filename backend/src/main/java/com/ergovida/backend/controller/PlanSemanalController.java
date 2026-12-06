package com.ergovida.backend.controller;

import java.time.LocalDate;
import java.util.List;

import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.CrossOrigin;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import com.ergovida.backend.config.RoleGuard;
import com.ergovida.backend.dto.PlanDiaDTO;
import com.ergovida.backend.dto.PlanSemanalDTO;
import com.ergovida.backend.dto.PlanSemanalRequest;
import com.ergovida.backend.model.User;
import com.ergovida.backend.service.PlanSemanalResolver;
import com.ergovida.backend.service.PlanSemanalService;
import com.ergovida.backend.service.RoleService;

import jakarta.servlet.http.HttpServletRequest;

/**
 * API del plan semanal global.
 *
 * - Usuario autenticado: consulta su meta/progreso del día (calculado en servidor).
 * - Líder SST: consulta y guarda la versión del plan semanal.
 */
@RestController
@RequestMapping("/api/plan-semanal")
@CrossOrigin(origins = "*")
public class PlanSemanalController {

    private final PlanSemanalService planSemanalService;
    private final RoleGuard roleGuard;

    public PlanSemanalController(PlanSemanalService planSemanalService, RoleGuard roleGuard) {
        this.planSemanalService = planSemanalService;
        this.roleGuard = roleGuard;
    }

    @GetMapping("/mi-dia")
    public ResponseEntity<PlanDiaDTO> miDia(
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate fecha,
            HttpServletRequest request) {
        User usuario = roleGuard.requireUser(request);
        LocalDate dia = fecha == null ? PlanSemanalResolver.hoyBogota() : fecha;
        return ResponseEntity.ok(planSemanalService.progresoDia(usuario.getId(), dia));
    }

    @GetMapping("/mi-semana")
    public ResponseEntity<List<PlanDiaDTO>> miSemana(
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate fecha,
            HttpServletRequest request) {
        User usuario = roleGuard.requireUser(request);
        LocalDate dia = fecha == null ? PlanSemanalResolver.hoyBogota() : fecha;
        return ResponseEntity.ok(planSemanalService.progresoSemana(usuario.getId(), dia));
    }

    @GetMapping("/usuario")
    public ResponseEntity<List<PlanDiaDTO>> semanaDeUsuario(
            @RequestParam Long usuarioId,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate fecha,
            HttpServletRequest request) {
        roleGuard.requireRole(request, RoleService.LIDER_SST);
        LocalDate dia = fecha == null ? PlanSemanalResolver.hoyBogota() : fecha;
        return ResponseEntity.ok(planSemanalService.progresoSemana(usuarioId, dia));
    }

    @GetMapping
    public ResponseEntity<PlanSemanalDTO> obtener(
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate fecha,
            HttpServletRequest request) {
        roleGuard.requireRole(request, RoleService.LIDER_SST);
        return ResponseEntity.ok(planSemanalService.planParaEditar(fecha));
    }

    @PutMapping
    public ResponseEntity<PlanSemanalDTO> guardar(
            @RequestBody PlanSemanalRequest body,
            HttpServletRequest request) {
        User lider = roleGuard.requireRole(request, RoleService.LIDER_SST);
        return ResponseEntity.ok(planSemanalService.guardar(body, lider.getId()));
    }
}
