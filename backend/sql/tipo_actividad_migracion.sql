-- ============================================================================
-- ErgoVida · Tipificar los registros de actividad
-- PostgreSQL / Supabase
--
-- Ejecutar completo en el SQL Editor de Supabase después de:
--   00_base_ergovida.sql
--   recordatorios_globales.sql
--   alertas_soporte_push.sql
--   canal_recordatorios_globales.sql
--
-- Es seguro ejecutarlo más de una vez: la columna se crea solo si no existe.
-- Los registros anteriores a la columna `tipo` se clasifican como
-- `ejercicio_detectado` para conservar el progreso del Líder SST y los logros.
-- No borra ni modifica ningún otro dato.
-- Equivalente PostgreSQL de backend/sql/mysql/tipo_actividad_migracion.sql.
-- ============================================================================

alter table public.pausas_realizadas
    add column if not exists tipo varchar(32);

update public.pausas_realizadas
   set tipo = 'ejercicio_detectado'
 where tipo is null or btrim(tipo) = '';

alter table public.pausas_realizadas
    alter column tipo set default 'ejercicio_detectado';

alter table public.pausas_realizadas
    alter column tipo set not null;

-- Restricción de valores. Se crea como NOT VALID para no bloquear la
-- migración si Aiven trae algún valor inesperado; luego se valida.
do $$
begin
    if not exists (
        select 1
          from pg_constraint
         where conname = 'pausas_realizadas_tipo_ck'
           and connamespace = 'public'::regnamespace
    ) then
        alter table public.pausas_realizadas
            add constraint pausas_realizadas_tipo_ck
            check (tipo in ('ejercicio_detectado', 'rutina_adicional')) not valid;
    end if;
end $$;

alter table public.pausas_realizadas
    validate constraint pausas_realizadas_tipo_ck;

-- Verificación: `sin_tipo` debe ser 0.
select
    count(*) filter (where tipo is null or btrim(tipo) = '') as sin_tipo,
    count(*) as registros_totales
  from public.pausas_realizadas;

select tipo, count(*) as registros
  from public.pausas_realizadas
 group by tipo
 order by tipo;
