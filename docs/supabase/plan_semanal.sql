-- ============================================================================
-- ErgoVida · Planificador semanal del Líder SST
-- Ejecutar completo en el SQL Editor de Supabase (PostgreSQL).
--
-- Este script SOLO crea objetos nuevos. No borra ni modifica datos existentes.
-- Las tablas del plan son versionadas: cada guardado inserta una fila nueva en
-- planes_semanales y nunca sobrescribe el historial.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Tabla de versiones del plan
-- ----------------------------------------------------------------------------
create table if not exists public.planes_semanales (
    id              bigint generated always as identity primary key,
    modo            varchar(16) not null
                    check (modo in ('FIJO', 'SEMANAL')),
    -- Lunes ISO (1 = lunes ... 7 = domingo) de la semana para modo SEMANAL.
    semana_inicio   date,
    -- Momento desde el cual esta versión aplica. En SEMANAL se combina con
    -- semana_inicio para no adelantar planes de semanas futuras.
    vigente_desde   timestamptz not null default now(),
    activo          boolean not null default true,
    creado_por      bigint,
    creado_en       timestamptz not null default now(),
    actualizado_en  timestamptz not null default now(),
    constraint planes_semanales_semana_inicio_ck
        check (modo = 'FIJO' or semana_inicio is not null)
);

comment on table public.planes_semanales is
    'Versiones del plan semanal global definido por el Líder SST.';
comment on column public.planes_semanales.vigente_desde is
    'Instante desde el que aplica la versión. Se resuelve en America/Bogota.';
comment on column public.planes_semanales.semana_inicio is
    'Lunes de la semana (ISO) para el modo SEMANAL; NULL en modo FIJO.';

-- ----------------------------------------------------------------------------
-- 2. Ejercicios asignados a cada día de una versión
-- ----------------------------------------------------------------------------
create table if not exists public.plan_ejercicios (
    id            bigint generated always as identity primary key,
    plan_id       bigint not null
                  references public.planes_semanales (id) on delete cascade,
    -- 1 = lunes ... 7 = domingo (ISO-8601).
    dia_semana    smallint not null check (dia_semana between 1 and 7),
    ejercicio_id  bigint not null
                  references public.ejercicios (id),
    cantidad      integer not null check (cantidad between 1 and 1000),
    orden         integer not null default 0,
    constraint plan_ejercicios_plan_dia_ejercicio_uk
        unique (plan_id, dia_semana, ejercicio_id)
);

comment on table public.plan_ejercicios is
    'Ejercicios y cantidad diaria asignados a una versión del plan.';
comment on column public.plan_ejercicios.dia_semana is
    'Día ISO: 1 = lunes ... 7 = domingo.';

-- ----------------------------------------------------------------------------
-- 3. Índices para resolver el plan vigente y leer un día concreto
-- ----------------------------------------------------------------------------
create index if not exists planes_semanales_vigencia_idx
    on public.planes_semanales (vigente_desde desc, id desc)
    where activo = true;

create index if not exists plan_ejercicios_plan_dia_idx
    on public.plan_ejercicios (plan_id, dia_semana, orden, id);

-- ----------------------------------------------------------------------------
-- 4. Seguridad a nivel de fila (RLS)
--
-- El backend Spring escribe con el usuario de PostgreSQL (dueño de las
-- tablas), por lo que puede escribir el plan sin restricciones. Estas políticas
-- son la defensa adicional para cualquier acceso directo con la clave pública:
--   - Cualquier usuario autenticado puede LEER el plan.
--   - Solo el rol LIDER_SST puede crear, editar o borrar.
-- ----------------------------------------------------------------------------
alter table public.planes_semanales enable row level security;
alter table public.plan_ejercicios enable row level security;

-- Función auxiliar: ¿el correo del JWT pertenece a un Líder SST activo?
create or replace function public.es_lider_sst()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (
        select 1
        from public.usuarios u
        where lower(trim(u.correo)) =
              lower(trim(coalesce(auth.jwt() ->> 'email', '')))
          and upper(trim(u.rol)) = 'LIDER_SST'
          and coalesce(u.activo, true) = true
    );
$$;

revoke all on function public.es_lider_sst() from public;
grant execute on function public.es_lider_sst() to authenticated;

-- Lectura para usuarios autenticados.
drop policy if exists planes_semanales_lectura on public.planes_semanales;
create policy planes_semanales_lectura
    on public.planes_semanales
    for select
    to authenticated
    using (true);

drop policy if exists plan_ejercicios_lectura on public.plan_ejercicios;
create policy plan_ejercicios_lectura
    on public.plan_ejercicios
    for select
    to authenticated
    using (true);

-- Escritura exclusiva del Líder SST.
drop policy if exists planes_semanales_lider_insert on public.planes_semanales;
create policy planes_semanales_lider_insert
    on public.planes_semanales
    for insert
    to authenticated
    with check (public.es_lider_sst());

drop policy if exists planes_semanales_lider_update on public.planes_semanales;
create policy planes_semanales_lider_update
    on public.planes_semanales
    for update
    to authenticated
    using (public.es_lider_sst())
    with check (public.es_lider_sst());

drop policy if exists planes_semanales_lider_delete on public.planes_semanales;
create policy planes_semanales_lider_delete
    on public.planes_semanales
    for delete
    to authenticated
    using (public.es_lider_sst());

drop policy if exists plan_ejercicios_lider_insert on public.plan_ejercicios;
create policy plan_ejercicios_lider_insert
    on public.plan_ejercicios
    for insert
    to authenticated
    with check (public.es_lider_sst());

drop policy if exists plan_ejercicios_lider_update on public.plan_ejercicios;
create policy plan_ejercicios_lider_update
    on public.plan_ejercicios
    for update
    to authenticated
    using (public.es_lider_sst())
    with check (public.es_lider_sst());

drop policy if exists plan_ejercicios_lider_delete on public.plan_ejercicios;
create policy plan_ejercicios_lider_delete
    on public.plan_ejercicios
    for delete
    to authenticated
    using (public.es_lider_sst());

-- ============================================================================
-- Fin del script. Verificación rápida:
--   select * from public.planes_semanales order by vigente_desde desc;
--   select * from public.plan_ejercicios order by plan_id, dia_semana, orden;
-- ============================================================================
