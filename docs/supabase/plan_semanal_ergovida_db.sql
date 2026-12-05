-- ============================================================================
-- ErgoVida · Planificador semanal en ergovida_db (Supabase/PostgreSQL)
--
-- Ejecutar completo en el SQL Editor de Supabase DESPUÉS de
-- docs/supabase/ergovida_db_completar.sql.
--
-- Crea SOLO los objetos del planificador dentro del esquema ergovida_db.
-- No borra ni modifica datos de public ni de ergovida_db.
--
-- Motivo: el backend usa ergovida_db como esquema oficial (datos reales y
-- llaves foráneas). Este script deja planes_semanales y plan_ejercicios junto
-- a usuarios y ejercicios de ergovida_db.
--
-- Idempotente: puede ejecutarse más de una vez. Si las tablas ya existen,
-- agrega las columnas, restricciones, índices y políticas que falten.
-- ============================================================================

create schema if not exists ergovida_db;

-- Las llaves foráneas apuntan al esquema oficial. Verifica que las tablas
-- base existan para dar un mensaje claro si se ejecuta fuera de orden.
do $$
begin
    if to_regclass('ergovida_db.usuarios') is null
       or to_regclass('ergovida_db.ejercicios') is null then
        raise exception
            'Faltan ergovida_db.usuarios o ergovida_db.ejercicios. Ejecuta primero docs/supabase/ergovida_db_completar.sql.';
    end if;
end $$;

-- ----------------------------------------------------------------------------
-- 1. Tabla de versiones del plan
-- ----------------------------------------------------------------------------
create table if not exists ergovida_db.planes_semanales (
    id              bigint generated always as identity primary key,
    modo            varchar(16) not null,
    -- Lunes ISO (1 = lunes ... 7 = domingo) de la semana para modo SEMANAL.
    semana_inicio   date,
    -- Momento desde el cual esta versión aplica. En SEMANAL se combina con
    -- semana_inicio para no adelantar planes de semanas futuras.
    vigente_desde   timestamptz not null default now(),
    activo          boolean not null default true,
    creado_por      bigint,
    creado_en       timestamptz not null default now(),
    actualizado_en  timestamptz not null default now(),
    constraint planes_semanales_modo_ck
        check (modo in ('FIJO', 'SEMANAL')),
    constraint planes_semanales_semana_inicio_ck
        check (modo = 'FIJO' or semana_inicio is not null),
    constraint planes_semanales_creado_por_fk
        foreign key (creado_por) references ergovida_db.usuarios (id)
        on delete set null
);

comment on table ergovida_db.planes_semanales is
    'Versiones del plan semanal global definido por el Líder SST.';
comment on column ergovida_db.planes_semanales.vigente_desde is
    'Instante desde el que aplica la versión. Se resuelve en America/Bogota.';
comment on column ergovida_db.planes_semanales.semana_inicio is
    'Lunes de la semana (ISO) para el modo SEMANAL; NULL en modo FIJO.';

-- ----------------------------------------------------------------------------
-- 2. Ejercicios asignados a cada día de una versión
-- ----------------------------------------------------------------------------
create table if not exists ergovida_db.plan_ejercicios (
    id            bigint generated always as identity primary key,
    plan_id       bigint not null,
    -- 1 = lunes ... 7 = domingo (ISO-8601).
    dia_semana    smallint not null,
    ejercicio_id  bigint not null,
    cantidad      integer not null,
    orden         integer not null default 0,
    constraint plan_ejercicios_plan_fk
        foreign key (plan_id) references ergovida_db.planes_semanales (id)
        on delete cascade,
    constraint plan_ejercicios_ejercicio_fk
        foreign key (ejercicio_id) references ergovida_db.ejercicios (id),
    constraint plan_ejercicios_dia_ck
        check (dia_semana between 1 and 7),
    constraint plan_ejercicios_cantidad_ck
        check (cantidad between 1 and 1000),
    constraint plan_ejercicios_plan_dia_ejercicio_uk
        unique (plan_id, dia_semana, ejercicio_id)
);

comment on table ergovida_db.plan_ejercicios is
    'Ejercicios y cantidad diaria asignados a una versión del plan.';
comment on column ergovida_db.plan_ejercicios.dia_semana is
    'Día ISO: 1 = lunes ... 7 = domingo.';

-- ----------------------------------------------------------------------------
-- 3. Reparar tablas creadas por una versión anterior del script
--    (agrega solo lo que falte; no borra ni renombra nada)
-- ----------------------------------------------------------------------------
alter table ergovida_db.planes_semanales
    add column if not exists modo varchar(16);
alter table ergovida_db.planes_semanales
    add column if not exists semana_inicio date;
alter table ergovida_db.planes_semanales
    add column if not exists vigente_desde timestamptz not null default now();
alter table ergovida_db.planes_semanales
    add column if not exists activo boolean not null default true;
alter table ergovida_db.planes_semanales
    add column if not exists creado_por bigint;
alter table ergovida_db.planes_semanales
    add column if not exists creado_en timestamptz not null default now();
alter table ergovida_db.planes_semanales
    add column if not exists actualizado_en timestamptz not null default now();

alter table ergovida_db.plan_ejercicios
    add column if not exists plan_id bigint;
alter table ergovida_db.plan_ejercicios
    add column if not exists dia_semana smallint;
alter table ergovida_db.plan_ejercicios
    add column if not exists ejercicio_id bigint;
alter table ergovida_db.plan_ejercicios
    add column if not exists cantidad integer;
alter table ergovida_db.plan_ejercicios
    add column if not exists orden integer not null default 0;

-- ----------------------------------------------------------------------------
-- 4. Restricciones que falten (no se eliminan las existentes)
-- ----------------------------------------------------------------------------
do $$
declare
    huerfanos bigint;
begin
    -- Modo FIJO/SEMANAL.
    if not exists (
        select 1
          from pg_constraint
         where conrelid = 'ergovida_db.planes_semanales'::regclass
           and conname in ('planes_semanales_modo_ck', 'planes_semanales_modo_check')
    ) then
        alter table ergovida_db.planes_semanales
            add constraint planes_semanales_modo_ck
            check (modo in ('FIJO', 'SEMANAL'));
    end if;

    -- En modo SEMANAL siempre debe existir el lunes de la semana.
    if not exists (
        select 1
          from pg_constraint
         where conrelid = 'ergovida_db.planes_semanales'::regclass
           and conname = 'planes_semanales_semana_inicio_ck'
    ) then
        alter table ergovida_db.planes_semanales
            add constraint planes_semanales_semana_inicio_ck
            check (modo = 'FIJO' or semana_inicio is not null);
    end if;

    -- Llave foránea de creado_por. Si hay planes antiguos con un creado_por
    -- que ya no existe en usuarios, se agrega NOT VALID para no romper la
    -- migración; las filas nuevas sí se validan.
    if not exists (
        select 1
          from pg_constraint
         where conrelid = 'ergovida_db.planes_semanales'::regclass
           and conname = 'planes_semanales_creado_por_fk'
    ) then
        select count(*)
          into huerfanos
          from ergovida_db.planes_semanales p
          left join ergovida_db.usuarios u on u.id = p.creado_por
         where p.creado_por is not null
           and u.id is null;

        if huerfanos = 0 then
            alter table ergovida_db.planes_semanales
                add constraint planes_semanales_creado_por_fk
                foreign key (creado_por) references ergovida_db.usuarios (id)
                on delete set null;
        else
            alter table ergovida_db.planes_semanales
                add constraint planes_semanales_creado_por_fk
                foreign key (creado_por) references ergovida_db.usuarios (id)
                on delete set null not valid;
            raise notice 'planes_semanales_creado_por_fk queda NOT VALID: % filas con creado_por huérfano.', huerfanos;
        end if;
    end if;

    -- FK plan_id -> planes_semanales. Igual que la anterior: si hay filas
    -- huérfanas, se agrega NOT VALID en vez de abortar la migración.
    if not exists (
        select 1
          from pg_constraint
         where conrelid = 'ergovida_db.plan_ejercicios'::regclass
           and conname in ('plan_ejercicios_plan_fk', 'plan_ejercicios_plan_id_fkey')
    ) then
        select count(*)
          into huerfanos
          from ergovida_db.plan_ejercicios pe
          left join ergovida_db.planes_semanales p on p.id = pe.plan_id
         where p.id is null;

        if huerfanos = 0 then
            alter table ergovida_db.plan_ejercicios
                add constraint plan_ejercicios_plan_fk
                foreign key (plan_id) references ergovida_db.planes_semanales (id)
                on delete cascade;
        else
            alter table ergovida_db.plan_ejercicios
                add constraint plan_ejercicios_plan_fk
                foreign key (plan_id) references ergovida_db.planes_semanales (id)
                on delete cascade not valid;
            raise notice 'plan_ejercicios_plan_fk queda NOT VALID: % filas con plan huérfano.', huerfanos;
        end if;
    end if;

    -- FK ejercicio_id -> ejercicios.
    if not exists (
        select 1
          from pg_constraint
         where conrelid = 'ergovida_db.plan_ejercicios'::regclass
           and conname in ('plan_ejercicios_ejercicio_fk', 'plan_ejercicios_ejercicio_id_fkey')
    ) then
        select count(*)
          into huerfanos
          from ergovida_db.plan_ejercicios pe
          left join ergovida_db.ejercicios e on e.id = pe.ejercicio_id
         where e.id is null;

        if huerfanos = 0 then
            alter table ergovida_db.plan_ejercicios
                add constraint plan_ejercicios_ejercicio_fk
                foreign key (ejercicio_id) references ergovida_db.ejercicios (id);
        else
            alter table ergovida_db.plan_ejercicios
                add constraint plan_ejercicios_ejercicio_fk
                foreign key (ejercicio_id) references ergovida_db.ejercicios (id) not valid;
            raise notice 'plan_ejercicios_ejercicio_fk queda NOT VALID: % filas con ejercicio huérfano.', huerfanos;
        end if;
    end if;

    -- Día ISO 1..7.
    if not exists (
        select 1
          from pg_constraint
         where conrelid = 'ergovida_db.plan_ejercicios'::regclass
           and conname in ('plan_ejercicios_dia_ck', 'plan_ejercicios_dia_semana_check')
    ) then
        alter table ergovida_db.plan_ejercicios
            add constraint plan_ejercicios_dia_ck
            check (dia_semana between 1 and 7);
    end if;

    -- Cantidad 1..1000.
    if not exists (
        select 1
          from pg_constraint
         where conrelid = 'ergovida_db.plan_ejercicios'::regclass
           and conname in ('plan_ejercicios_cantidad_ck', 'plan_ejercicios_cantidad_check')
    ) then
        alter table ergovida_db.plan_ejercicios
            add constraint plan_ejercicios_cantidad_ck
            check (cantidad between 1 and 1000);
    end if;
end $$;

-- Unicidad plan + día + ejercicio. Si hay duplicados, no se borra nada:
-- se informa y se conserva la tabla como está.
do $$
begin
    begin
        create unique index if not exists plan_ejercicios_plan_dia_ejercicio_uk
            on ergovida_db.plan_ejercicios (plan_id, dia_semana, ejercicio_id);
    exception when unique_violation then
        raise notice 'plan_ejercicios_plan_dia_ejercicio_uk no se creo: hay filas duplicadas en plan_ejercicios.';
    end;
end $$;

-- ----------------------------------------------------------------------------
-- 5. Índices para resolver el plan vigente y leer un día concreto
-- ----------------------------------------------------------------------------
create index if not exists planes_semanales_vigencia_idx
    on ergovida_db.planes_semanales (vigente_desde desc, id desc)
    where activo = true;

create index if not exists plan_ejercicios_plan_dia_idx
    on ergovida_db.plan_ejercicios (plan_id, dia_semana, orden, id);

create index if not exists plan_ejercicios_ejercicio_idx
    on ergovida_db.plan_ejercicios (ejercicio_id);

-- ----------------------------------------------------------------------------
-- 6. Seguridad a nivel de fila (RLS)
--
-- El backend Spring escribe con el usuario de PostgreSQL (dueño de las tablas),
-- por lo que puede escribir el plan sin restricciones. Estas políticas son la
-- defensa adicional para cualquier acceso directo con la clave pública:
--   - Cualquier usuario autenticado puede LEER el plan.
--   - Solo el rol LIDER_SST puede crear, editar o borrar.
-- ----------------------------------------------------------------------------
alter table ergovida_db.planes_semanales enable row level security;
alter table ergovida_db.plan_ejercicios enable row level security;

-- Función auxiliar: ¿el correo del JWT pertenece a un Líder SST activo?
create or replace function ergovida_db.es_lider_sst()
returns boolean
language sql
stable
security definer
set search_path = ergovida_db, pg_temp
as $$
    select exists (
        select 1
        from ergovida_db.usuarios u
        where lower(trim(u.correo)) =
              lower(trim(coalesce(auth.jwt() ->> 'email', '')))
          and upper(trim(u.rol)) = 'LIDER_SST'
          and coalesce(u.activo, true) = true
    );
$$;

-- El rol public de PostgreSQL no debe ejecutar la función.
revoke all on function ergovida_db.es_lider_sst() from public;
grant execute on function ergovida_db.es_lider_sst() to authenticated;

-- Permisos de esquema y tabla. RLS sigue limitando las filas.
grant usage on schema ergovida_db to authenticated;
grant select, insert, update, delete
    on ergovida_db.planes_semanales, ergovida_db.plan_ejercicios
    to authenticated;
grant usage, select on all sequences in schema ergovida_db to authenticated;

-- Lectura para usuarios autenticados.
drop policy if exists planes_semanales_lectura on ergovida_db.planes_semanales;
create policy planes_semanales_lectura
    on ergovida_db.planes_semanales
    for select
    to authenticated
    using (true);

drop policy if exists plan_ejercicios_lectura on ergovida_db.plan_ejercicios;
create policy plan_ejercicios_lectura
    on ergovida_db.plan_ejercicios
    for select
    to authenticated
    using (true);

-- Escritura exclusiva del Líder SST.
drop policy if exists planes_semanales_lider_insert on ergovida_db.planes_semanales;
create policy planes_semanales_lider_insert
    on ergovida_db.planes_semanales
    for insert
    to authenticated
    with check (ergovida_db.es_lider_sst());

drop policy if exists planes_semanales_lider_update on ergovida_db.planes_semanales;
create policy planes_semanales_lider_update
    on ergovida_db.planes_semanales
    for update
    to authenticated
    using (ergovida_db.es_lider_sst())
    with check (ergovida_db.es_lider_sst());

drop policy if exists planes_semanales_lider_delete on ergovida_db.planes_semanales;
create policy planes_semanales_lider_delete
    on ergovida_db.planes_semanales
    for delete
    to authenticated
    using (ergovida_db.es_lider_sst());

drop policy if exists plan_ejercicios_lider_insert on ergovida_db.plan_ejercicios;
create policy plan_ejercicios_lider_insert
    on ergovida_db.plan_ejercicios
    for insert
    to authenticated
    with check (ergovida_db.es_lider_sst());

drop policy if exists plan_ejercicios_lider_update on ergovida_db.plan_ejercicios;
create policy plan_ejercicios_lider_update
    on ergovida_db.plan_ejercicios
    for update
    to authenticated
    using (ergovida_db.es_lider_sst())
    with check (ergovida_db.es_lider_sst());

drop policy if exists plan_ejercicios_lider_delete on ergovida_db.plan_ejercicios;
create policy plan_ejercicios_lider_delete
    on ergovida_db.plan_ejercicios
    for delete
    to authenticated
    using (ergovida_db.es_lider_sst());

-- ============================================================================
-- Verificación rápida:
--   select * from ergovida_db.planes_semanales order by vigente_desde desc;
--   select * from ergovida_db.plan_ejercicios order by plan_id, dia_semana, orden;
--   select relname, relrowsecurity
--     from pg_class
--    where relnamespace = 'ergovida_db'::regnamespace
--      and relname in ('planes_semanales', 'plan_ejercicios');
-- ============================================================================
