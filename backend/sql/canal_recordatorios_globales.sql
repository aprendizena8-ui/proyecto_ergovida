-- ============================================================================
-- ErgoVida · Canal de entrega de los recordatorios globales
-- PostgreSQL / Supabase
--
-- Ejecutar completo en el SQL Editor de Supabase después de:
--   00_base_ergovida.sql
--   recordatorios_globales.sql
--   alertas_soporte_push.sql
--
-- Agrega la columna `canal` sin tocar los recordatorios existentes.
-- Valores permitidos: AMBOS (por defecto), PUSH, CORREO.
-- Equivalente PostgreSQL de backend/sql/mysql/canal_recordatorios_globales.sql.
-- ============================================================================

alter table public.recordatorios_globales
    add column if not exists canal varchar(10);

-- Los registros anteriores al canal se consideran AMBOS.
update public.recordatorios_globales
   set canal = 'AMBOS'
 where canal is null or btrim(canal) = '';

alter table public.recordatorios_globales
    alter column canal set default 'AMBOS';

alter table public.recordatorios_globales
    alter column canal set not null;

-- Restricción de valores. Se crea como NOT VALID para no bloquear la
-- migración si Aiven trae algún valor inesperado; luego se valida.
do $$
begin
    if not exists (
        select 1
          from pg_constraint
         where conname = 'recordatorios_globales_canal_ck'
           and connamespace = 'public'::regnamespace
    ) then
        alter table public.recordatorios_globales
            add constraint recordatorios_globales_canal_ck
            check (canal in ('AMBOS', 'PUSH', 'CORREO')) not valid;
    end if;
end $$;

alter table public.recordatorios_globales
    validate constraint recordatorios_globales_canal_ck;

-- Verificación:
--   select canal, count(*) from public.recordatorios_globales group by canal;
