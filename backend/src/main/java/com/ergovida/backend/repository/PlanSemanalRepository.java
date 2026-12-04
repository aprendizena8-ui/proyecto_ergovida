package com.ergovida.backend.repository;

import java.util.List;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import com.ergovida.backend.model.PlanSemanal;

@Repository
public interface PlanSemanalRepository extends JpaRepository<PlanSemanal, Long> {

    List<PlanSemanal> findByActivoTrueOrderByVigenteDesdeDescIdDesc();

    List<PlanSemanal> findAllByOrderByVigenteDesdeDescIdDesc();
}
