package com.ergovida.backend.repository;

import java.util.List;

import org.springframework.data.jpa.repository.JpaRepository;

import com.ergovida.backend.model.PlanEjercicio;

public interface PlanEjercicioRepository extends JpaRepository<PlanEjercicio, Long> {

    List<PlanEjercicio> findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(Long planId);

    List<PlanEjercicio> findByRecordatorioGlobalId(Long recordatorioGlobalId);
}
