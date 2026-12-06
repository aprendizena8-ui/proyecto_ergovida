-- ============================================================================
-- ErgoVida · Franjas horarias del plan semanal (ergovida_db)
--
-- Ejecutar completo en el SQL Editor de Supabase.
--
-- Agrega soporte para:
-- - hora/duración por ejercicio asignado en el plan (franja ligada a recordatorio)
-- - referencia opcional al recordatorio global
-- - marca en pausas_realizadas de si contó para SST y a qué asignación pertenece
--
-- Idempotente. No borra ni recalcula registros históricos.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. plan_ejercicios: hora de franja, duración y referencia al recordatorio
-- ----------------------------------------------------------------------------
alter table ergovida_db.plan_ejercicios
    add column if not exists hora time;

alter table ergovida_db.plan_ejercicios
    add column if not exists duracion_minutos integer not null default 60;

alter table ergovida_db.plan_ejercicios
    add column if not exists recordatorio_global_id bigint;

-- FK al recordatorio (nullable: permite histórico; el backend valida al guardar).
do $$
begin
    if not exists (
        select 1 from pg_constraint
         where conname = 'plan_ejercicios_recordatorio_fk'
           and conrelid = 'ergovida_db.plan_ejercicios'::regclass
    ) then
        alter table ergovida_db.plan_ejercicios
            add constraint plan_ejercicios_recordatorio_fk
            foreign key (recordatorio_global_id)
            references ergovida_db.recordatorios_globales (id)
            on delete restrict;
    end if;
end $$;

-- Rango válido de duración.
do $$
begin
    if not exists (
        select 1 from pg_constraint
         where conname = 'plan_ejercicios_duracion_ck'
           and conrelid = 'ergovida_db.plan_ejercicios'::regclass
    ) then
        alter table ergovida_db.plan_ejercicios
            add constraint plan_ejercicios_duracion_ck
            check (duracion_minutos between 5 and 480) not valid;
    end if;
end $$;
alter table ergovida_db.plan_ejercicios
    validate constraint plan_ejercicios_duracion_ck;

-- Reemplaza unique anterior (plan,dia,ejercicio) por (plan,dia,hora,ejercicio).
-- Esto permite el mismo ejercicio en franjas distintas del mismo día.
alter table ergovida_db.plan_ejercicios
    drop constraint if exists plan_ejercicios_plan_dia_ejercicio_uk;

create unique index if not exists plan_ejercicios_plan_dia_hora_ejercicio_uk
    on ergovida_db.plan_ejercicios (plan_id, dia_semana, hora, ejercicio_id);

create index if not exists plan_ejercicios_plan_dia_hora_idx
    on ergovida_db.plan_ejercicios (plan_id, dia_semana, hora, orden, id);

create index if not exists plan_ejercicios_recordatorio_idx
    on ergovida_db.plan_ejercicios (recordatorio_global_id);

-- ----------------------------------------------------------------------------
-- 2. pausas_realizadas: ¿contó para SST? y asignación de plan
-- ----------------------------------------------------------------------------
alter table ergovida_db.pausas_realizadas
    add column if not exists cuenta_sst boolean not null default false;

alter table ergovida_db.pausas_realizadas
    add column if not exists plan_ejercicio_id bigint;

do $$
begin
    if not exists (
        select 1 from pg_constraint
         where conname = 'pausas_realizadas_plan_ejercicio_fk'
           and conrelid = 'ergovida_db.pausas_realizadas'::regclass
    ) then
        alter table ergovida_db.pausas_realizadas
            add constraint pausas_realizadas_plan_ejercicio_fk
            foreign key (plan_ejercicio_id)
            references ergovida_db.plan_ejercicios (id)
            on delete set null;
    end if;
end $$;

create index if not exists pausas_realizadas_plan_ejercicio_idx
    on ergovida_db.pausas_realizadas (plan_ejercicio_id);

create index if not exists pausas_realizadas_cuenta_sst_idx
    on ergovida_db.pausas_realizadas (usuario_id, fecha, cuenta_sst);

-- ----------------------------------------------------------------------------
-- 3. Backfill conservador (no recalcula reglas nuevas de franja)
--
-- Los registros históricos anteriores a las franjas no tienen asignación de
-- plan. Se marca cuenta_sst=true solo para los que ya contaban bajo la regla
-- anterior: ejercicio detectado y completado. Las rutinas quedan en false.
-- No se modifica la fecha, tipo, completada ni se infiere franja.
-- ----------------------------------------------------------------------------
update ergovida_db.pausas_realizadas
   set cuenta_sst = true
 where cuenta_sst = false
   and completada = true
   and tipo = 'ejercicio_detectado';

-- ----------------------------------------------------------------------------
-- 4. Verificación (ejecutar por separado)
-- ----------------------------------------------------------------------------
-- Columnas del plan:
-- select column_name, data_type, is_nullable, column_default
--   from information_schema.columns
--  where table_schema='ergovida_db' and table_name='plan_ejercicios'
--  order by ordinal_position;
--
-- Columnas de pausas:
-- select column_name, data_type, is_nullable, column_default
--   from information_schema.columns
--  where table_schema='ergovida_db' and table_name='pausas_realizadas'
--  order by ordinal_position;
--
-- Asignaciones sin hora (deben reasignarse desde el planificador):
-- select id, plan_id, dia_semana, ejercicio_id
--   from ergovida_db.plan_ejercicios where hora is null;
-- ============================================================================
