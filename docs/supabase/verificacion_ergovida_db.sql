-- ============================================================================
-- ErgoVida · Verificación rápida del esquema ergovida_db (solo lectura)
--
-- Ejecutar en el SQL Editor de Supabase. No modifica datos.
-- ============================================================================

-- 1) Tablas presentes
select table_name
  from information_schema.tables
 where table_schema = 'ergovida_db'
 order by table_name;

-- 2) Columnas críticas que usa el backend
select table_name, column_name, data_type, is_nullable, column_default
  from information_schema.columns
 where table_schema = 'ergovida_db'
   and (
     (table_name = 'recordatorios_globales' and column_name in ('canal', 'activo', 'dias_semana'))
     or (table_name = 'pausas_realizadas' and column_name = 'tipo')
     or (table_name = 'horarios' and column_name = 'ultimo_envio')
     or (table_name = 'usuarios' and column_name in ('recordatorios_correo', 'recordatorios', 'activo'))
     or (table_name = 'dispositivos_push')
     or (table_name = 'alertas_error')
     or (table_name = 'recordatorios_envios_historial')
   )
 order by table_name, ordinal_position;

-- 3) FKs del plan (deben apuntar a ergovida_db)
select
    tc.table_name,
    kcu.column_name,
    ccu.table_schema as fk_schema,
    ccu.table_name   as fk_table,
    ccu.column_name  as fk_column
from information_schema.table_constraints tc
join information_schema.key_column_usage kcu
  on tc.constraint_name = kcu.constraint_name
 and tc.table_schema = kcu.table_schema
join information_schema.constraint_column_usage ccu
  on ccu.constraint_name = tc.constraint_name
 and ccu.table_schema = tc.table_schema
where tc.constraint_type = 'FOREIGN KEY'
  and tc.table_schema = 'ergovida_db'
  and tc.table_name in ('planes_semanales', 'plan_ejercicios')
order by tc.table_name, kcu.column_name;

-- 4) Catálogo de ejercicios (EjercicioSeeder compara por nombre)
select count(*) as total_ejercicios from ergovida_db.ejercicios;
select nombre, categoria, duracion from ergovida_db.ejercicios order by lower(nombre);

-- Posibles duplicados por nombre normalizado (lo que detecta el seeder)
select lower(trim(nombre)) as nombre_normalizado, count(*) as filas
  from ergovida_db.ejercicios
 group by lower(trim(nombre))
having count(*) > 1
 order by filas desc, nombre_normalizado;
