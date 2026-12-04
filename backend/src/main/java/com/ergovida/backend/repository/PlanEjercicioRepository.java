package com.ergovida.backend.repository;

import java.util.List;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import com.ergovida.backend.model.PlanEjercicio;

@Repository
public interface PlanEjercicioRepository extends JpaRepository<PlanEjercicio, Long> {

    List<PlanEjercicio> findByPlanIdOrderByDiaSemanaAscOrdenAscIdAsc(Long planId);

    List<PlanEjercicio> findByPlanIdInOrderByDiaSemanaAscOrdenAscIdAsc(List<Long> planIds);
}
