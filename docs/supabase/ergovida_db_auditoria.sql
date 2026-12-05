-- ============================================================================
-- ErgoVida · Auditoría de solo lectura del esquema ergovida_db
--
-- Ejecutar en el SQL Editor de Supabase DESPUÉS de:
--   1. docs/supabase/ergovida_db_completar.sql
--   2. docs/supabase/plan_semanal_ergovida_db.sql
--
-- No crea, modifica ni borra nada. Sirve para comprobar que el esquema
-- oficial tiene todas las tablas/columnas que usa el backend y que el
-- catálogo de ejercicios está completo y sin duplicados.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. ¿Existe el esquema y las 18 tablas que usa el backend?
-- ----------------------------------------------------------------------------
select 'ergovida_db' as esquema,
       to_regnamespace('ergovida_db') is not null as existe;

with esperadas(tabla) as (
    values
        ('usuarios'),
        ('ejercicios'),
        ('rutinas'),
        ('detalle_rutina'),
        ('horarios'),
        ('pausas_realizadas'),
        ('estadisticas'),
        ('codigos_verificacion'),
        ('system_logs'),
        ('recordatorios_globales'),
        ('recordatorios_globales_envios'),
        ('correos_administradores'),
        ('solicitudes_ayuda'),
        ('dispositivos_push'),
        ('alertas_error'),
        ('recordatorios_envios_historial'),
        ('planes_semanales'),
        ('plan_ejercicios')
)
select e.tabla,
       case when t.table_name is null then 'FALTA' else 'OK' end as estado
  from esperadas e
  left join information_schema.tables t
    on t.table_schema = 'ergovida_db'
   and t.table_name = e.tabla
 order by e.tabla;

-- ----------------------------------------------------------------------------
-- 2. Columnas que espera el backend y que faltan en ergovida_db
--    (si no devuelve filas, no falta ninguna)
-- ----------------------------------------------------------------------------
with esperadas(tabla, columna) as (
    values
        ('usuarios', 'id'), ('usuarios', 'nombre'), ('usuarios', 'correo'),
        ('usuarios', 'password'), ('usuarios', 'rol'), ('usuarios', 'foto_perfil'),
        ('usuarios', 'avatar'), ('usuarios', 'activo'), ('usuarios', 'notificaciones'),
        ('usuarios', 'recordatorios'), ('usuarios', 'recordatorios_correo'),

        ('ejercicios', 'id'), ('ejercicios', 'nombre'), ('ejercicios', 'descripcion'),
        ('ejercicios', 'duracion'), ('ejercicios', 'categoria'),

        ('rutinas', 'id'), ('rutinas', 'nombre'), ('rutinas', 'descripcion'),

        ('detalle_rutina', 'rutina_id'), ('detalle_rutina', 'ejercicio_id'),

        ('horarios', 'id'), ('horarios', 'usuario_id'), ('horarios', 'hora'),
        ('horarios', 'ultimo_envio'),

        ('pausas_realizadas', 'id'), ('pausas_realizadas', 'usuario_id'),
        ('pausas_realizadas', 'ejercicio_id'), ('pausas_realizadas', 'fecha'),
        ('pausas_realizadas', 'completada'), ('pausas_realizadas', 'tipo'),

        ('estadisticas', 'id'), ('estadisticas', 'usuario_id'),
        ('estadisticas', 'pausas_realizadas'), ('estadisticas', 'minutos_activos'),
        ('estadisticas', 'fecha'),

        ('codigos_verificacion', 'id'), ('codigos_verificacion', 'correo'),
        ('codigos_verificacion', 'codigo'), ('codigos_verificacion', 'fecha_creacion'),
        ('codigos_verificacion', 'usado'), ('codigos_verificacion', 'expira_en'),

        ('system_logs', 'id'), ('system_logs', 'fecha_hora'), ('system_logs', 'nivel'),
        ('system_logs', 'origen_ip'), ('system_logs', 'mensaje'),

        ('recordatorios_globales', 'id'), ('recordatorios_globales', 'hora'),
        ('recordatorios_globales', 'dias_semana'), ('recordatorios_globales', 'mensaje'),
        ('recordatorios_globales', 'activo'), ('recordatorios_globales', 'creado_por'),
        ('recordatorios_globales', 'fecha_creacion'), ('recordatorios_globales', 'canal'),

        ('recordatorios_globales_envios', 'id'),
        ('recordatorios_globales_envios', 'recordatorio_id'),
        ('recordatorios_globales_envios', 'usuario_id'),
        ('recordatorios_globales_envios', 'fecha'),

        ('correos_administradores', 'id'), ('correos_administradores', 'correo'),
        ('correos_administradores', 'nombre'), ('correos_administradores', 'activo'),
        ('correos_administradores', 'fecha_creacion'),

        ('solicitudes_ayuda', 'id'), ('solicitudes_ayuda', 'usuario_id'),
        ('solicitudes_ayuda', 'nombre'), ('solicitudes_ayuda', 'correo'),
        ('solicitudes_ayuda', 'rol'), ('solicitudes_ayuda', 'asunto'),
        ('solicitudes_ayuda', 'descripcion'), ('solicitudes_ayuda', 'estado'),
        ('solicitudes_ayuda', 'fecha_creacion'), ('solicitudes_ayuda', 'fecha_resolucion'),

        ('dispositivos_push', 'id'), ('dispositivos_push', 'usuario_id'),
        ('dispositivos_push', 'token'), ('dispositivos_push', 'plataforma'),
        ('dispositivos_push', 'activo'), ('dispositivos_push', 'fecha_registro'),
        ('dispositivos_push', 'fecha_actualizacion'),

        ('alertas_error', 'id'), ('alertas_error', 'clave'), ('alertas_error', 'tipo'),
        ('alertas_error', 'modulo'), ('alertas_error', 'mensaje'),
        ('alertas_error', 'veces'), ('alertas_error', 'primera_vez'),
        ('alertas_error', 'ultimo_envio'),

        ('recordatorios_envios_historial', 'id'),
        ('recordatorios_envios_historial', 'tipo_recordatorio'),
        ('recordatorios_envios_historial', 'recordatorio_id'),
        ('recordatorios_envios_historial', 'horario_id'),
        ('recordatorios_envios_historial', 'usuario_id'),
        ('recordatorios_envios_historial', 'canal'),
        ('recordatorios_envios_historial', 'exito'),
        ('recordatorios_envios_historial', 'error'),
        ('recordatorios_envios_historial', 'fecha'),
        ('recordatorios_envios_historial', 'fecha_hora'),

        ('planes_semanales', 'id'), ('planes_semanales', 'modo'),
        ('planes_semanales', 'semana_inicio'), ('planes_semanales', 'vigente_desde'),
        ('planes_semanales', 'activo'), ('planes_semanales', 'creado_por'),
        ('planes_semanales', 'creado_en'), ('planes_semanales', 'actualizado_en'),

        ('plan_ejercicios', 'id'), ('plan_ejercicios', 'plan_id'),
        ('plan_ejercicios', 'dia_semana'), ('plan_ejercicios', 'ejercicio_id'),
        ('plan_ejercicios', 'cantidad'), ('plan_ejercicios', 'orden')
)
select e.tabla, e.columna
  from esperadas e
  left join information_schema.columns c
    on c.table_schema = 'ergovida_db'
   and c.table_name = e.tabla
   and c.column_name = e.columna
 where c.column_name is null
 order by e.tabla, e.columna;

-- Resumen: cuántas columnas faltan en total.
with esperadas(tabla, columna) as (
    values
        ('usuarios', 'id'), ('usuarios', 'nombre'), ('usuarios', 'correo'),
        ('usuarios', 'password'), ('usuarios', 'rol'), ('usuarios', 'foto_perfil'),
        ('usuarios', 'avatar'), ('usuarios', 'activo'), ('usuarios', 'notificaciones'),
        ('usuarios', 'recordatorios'), ('usuarios', 'recordatorios_correo'),
        ('ejercicios', 'id'), ('ejercicios', 'nombre'), ('ejercicios', 'descripcion'),
        ('ejercicios', 'duracion'), ('ejercicios', 'categoria'),
        ('rutinas', 'id'), ('rutinas', 'nombre'), ('rutinas', 'descripcion'),
        ('detalle_rutina', 'rutina_id'), ('detalle_rutina', 'ejercicio_id'),
        ('horarios', 'id'), ('horarios', 'usuario_id'), ('horarios', 'hora'),
        ('horarios', 'ultimo_envio'),
        ('pausas_realizadas', 'id'), ('pausas_realizadas', 'usuario_id'),
        ('pausas_realizadas', 'ejercicio_id'), ('pausas_realizadas', 'fecha'),
        ('pausas_realizadas', 'completada'), ('pausas_realizadas', 'tipo'),
        ('estadisticas', 'id'), ('estadisticas', 'usuario_id'),
        ('estadisticas', 'pausas_realizadas'), ('estadisticas', 'minutos_activos'),
        ('estadisticas', 'fecha'),
        ('codigos_verificacion', 'id'), ('codigos_verificacion', 'correo'),
        ('codigos_verificacion', 'codigo'), ('codigos_verificacion', 'fecha_creacion'),
        ('codigos_verificacion', 'usado'), ('codigos_verificacion', 'expira_en'),
        ('system_logs', 'id'), ('system_logs', 'fecha_hora'), ('system_logs', 'nivel'),
        ('system_logs', 'origen_ip'), ('system_logs', 'mensaje'),
        ('recordatorios_globales', 'id'), ('recordatorios_globales', 'hora'),
        ('recordatorios_globales', 'dias_semana'), ('recordatorios_globales', 'mensaje'),
        ('recordatorios_globales', 'activo'), ('recordatorios_globales', 'creado_por'),
        ('recordatorios_globales', 'fecha_creacion'), ('recordatorios_globales', 'canal'),
        ('recordatorios_globales_envios', 'id'),
        ('recordatorios_globales_envios', 'recordatorio_id'),
        ('recordatorios_globales_envios', 'usuario_id'),
        ('recordatorios_globales_envios', 'fecha'),
        ('correos_administradores', 'id'), ('correos_administradores', 'correo'),
        ('correos_administradores', 'nombre'), ('correos_administradores', 'activo'),
        ('correos_administradores', 'fecha_creacion'),
        ('solicitudes_ayuda', 'id'), ('solicitudes_ayuda', 'usuario_id'),
        ('solicitudes_ayuda', 'nombre'), ('solicitudes_ayuda', 'correo'),
        ('solicitudes_ayuda', 'rol'), ('solicitudes_ayuda', 'asunto'),
        ('solicitudes_ayuda', 'descripcion'), ('solicitudes_ayuda', 'estado'),
        ('solicitudes_ayuda', 'fecha_creacion'), ('solicitudes_ayuda', 'fecha_resolucion'),
        ('dispositivos_push', 'id'), ('dispositivos_push', 'usuario_id'),
        ('dispositivos_push', 'token'), ('dispositivos_push', 'plataforma'),
        ('dispositivos_push', 'activo'), ('dispositivos_push', 'fecha_registro'),
        ('dispositivos_push', 'fecha_actualizacion'),
        ('alertas_error', 'id'), ('alertas_error', 'clave'), ('alertas_error', 'tipo'),
        ('alertas_error', 'modulo'), ('alertas_error', 'mensaje'),
        ('alertas_error', 'veces'), ('alertas_error', 'primera_vez'),
        ('alertas_error', 'ultimo_envio'),
        ('recordatorios_envios_historial', 'id'),
        ('recordatorios_envios_historial', 'tipo_recordatorio'),
        ('recordatorios_envios_historial', 'recordatorio_id'),
        ('recordatorios_envios_historial', 'horario_id'),
        ('recordatorios_envios_historial', 'usuario_id'),
        ('recordatorios_envios_historial', 'canal'),
        ('recordatorios_envios_historial', 'exito'),
        ('recordatorios_envios_historial', 'error'),
        ('recordatorios_envios_historial', 'fecha'),
        ('recordatorios_envios_historial', 'fecha_hora'),
        ('planes_semanales', 'id'), ('planes_semanales', 'modo'),
        ('planes_semanales', 'semana_inicio'), ('planes_semanales', 'vigente_desde'),
        ('planes_semanales', 'activo'), ('planes_semanales', 'creado_por'),
        ('planes_semanales', 'creado_en'), ('planes_semanales', 'actualizado_en'),
        ('plan_ejercicios', 'id'), ('plan_ejercicios', 'plan_id'),
        ('plan_ejercicios', 'dia_semana'), ('plan_ejercicios', 'ejercicio_id'),
        ('plan_ejercicios', 'cantidad'), ('plan_ejercicios', 'orden')
)
select count(*) as columnas_faltantes
  from esperadas e
  left join information_schema.columns c
    on c.table_schema = 'ergovida_db'
   and c.table_name = e.tabla
   and c.column_name = e.columna
 where c.column_name is null;

-- ----------------------------------------------------------------------------
-- 3. Tipos de las columnas críticas (deben ser compatibles con Long/String)
-- ----------------------------------------------------------------------------
select table_name, column_name, data_type, udt_name, is_nullable, column_default
  from information_schema.columns
 where table_schema = 'ergovida_db'
   and (
        (table_name = 'usuarios' and column_name = 'id')
     or (table_name = 'ejercicios' and column_name = 'id')
     or (table_name = 'pausas_realizadas' and column_name in ('tipo', 'fecha'))
     or (table_name = 'recordatorios_globales' and column_name in ('canal', 'hora'))
     or (table_name = 'horarios' and column_name = 'ultimo_envio')
     or (table_name = 'planes_semanales' and column_name in ('vigente_desde', 'creado_por'))
     or (table_name = 'plan_ejercicios' and column_name in ('plan_id', 'ejercicio_id', 'dia_semana'))
   )
 order by table_name, ordinal_position;

-- ----------------------------------------------------------------------------
-- 4. Conteo de filas por tabla (control de datos reales)
-- ----------------------------------------------------------------------------
select 'usuarios' as tabla, count(*) as filas from ergovida_db.usuarios
union all select 'ejercicios', count(*) from ergovida_db.ejercicios
union all select 'rutinas', count(*) from ergovida_db.rutinas
union all select 'detalle_rutina', count(*) from ergovida_db.detalle_rutina
union all select 'horarios', count(*) from ergovida_db.horarios
union all select 'pausas_realizadas', count(*) from ergovida_db.pausas_realizadas
union all select 'estadisticas', count(*) from ergovida_db.estadisticas
union all select 'codigos_verificacion', count(*) from ergovida_db.codigos_verificacion
union all select 'system_logs', count(*) from ergovida_db.system_logs
union all select 'recordatorios_globales', count(*) from ergovida_db.recordatorios_globales
union all select 'recordatorios_globales_envios', count(*) from ergovida_db.recordatorios_globales_envios
union all select 'correos_administradores', count(*) from ergovida_db.correos_administradores
union all select 'solicitudes_ayuda', count(*) from ergovida_db.solicitudes_ayuda
union all select 'dispositivos_push', count(*) from ergovida_db.dispositivos_push
union all select 'alertas_error', count(*) from ergovida_db.alertas_error
union all select 'recordatorios_envios_historial', count(*) from ergovida_db.recordatorios_envios_historial
union all select 'planes_semanales', count(*) from ergovida_db.planes_semanales
union all select 'plan_ejercicios', count(*) from ergovida_db.plan_ejercicios
order by tabla;

-- Comparación con el respaldo de public (solo informativa; no se modifica).
select table_schema, count(*) as tablas_base
  from information_schema.tables
 where table_schema in ('ergovida_db', 'public')
   and table_type = 'BASE TABLE'
 group by table_schema
 order by table_schema;

-- ----------------------------------------------------------------------------
-- 5. RLS del planificador
-- ----------------------------------------------------------------------------
select c.relname as tabla,
       c.relrowsecurity as rls_habilitado,
       (select count(*)
          from pg_policies p
         where p.schemaname = 'ergovida_db'
           and p.tablename = c.relname) as politicas
  from pg_class c
 where c.relnamespace = 'ergovida_db'::regnamespace
   and c.relname in ('planes_semanales', 'plan_ejercicios')
 order by c.relname;

select policyname, tablename, cmd, roles, qual, with_check
  from pg_policies
 where schemaname = 'ergovida_db'
   and tablename in ('planes_semanales', 'plan_ejercicios')
 order by tablename, cmd, policyname;

-- ----------------------------------------------------------------------------
-- 6. Llaves foráneas del planificador
-- ----------------------------------------------------------------------------
select conname as restriccion,
       conrelid::regclass as tabla,
       confrelid::regclass as tabla_referenciada,
       convalidated as validada
  from pg_constraint
 where connamespace = 'ergovida_db'::regnamespace
   and contype = 'f'
   and conrelid in (
       'ergovida_db.planes_semanales'::regclass,
       'ergovida_db.plan_ejercicios'::regclass
   )
 order by conname;

-- ----------------------------------------------------------------------------
-- 7. Catálogo de ejercicios: datos, nombres esperados y duplicados
-- ----------------------------------------------------------------------------
select count(*) as total_ejercicios,
       count(distinct lower(btrim(nombre))) as nombres_normalizados
  from ergovida_db.ejercicios;

-- Catálogo completo (para revisión visual).
select id, nombre, categoria, duracion
  from ergovida_db.ejercicios
 order by id;

-- Nombres que el EjercicioSeeder espera y que aún no están en ergovida_db.
with esperados(nombre) as (
    values
        ('Estiramiento de Cuello'),
        ('Movilidad de Hombros'),
        ('Descanso Visual'),
        ('Movilidad de Muñecas'),
        ('Elevación de Brazos'),
        ('Flexión de Codos'),
        ('Apertura de Pecho'),
        ('Inclinación Lateral de Tronco'),
        ('Rotación de Cuello'),
        ('Flexión y Extensión de Cuello'),
        ('Círculos de Brazos'),
        ('Elevación Lateral de Brazos'),
        ('Abrazo de Oso'),
        ('Prensa de Palmas'),
        ('Estiramiento Cruzado de Hombro'),
        ('Postura de Cactus'),
        ('Encogimiento Alterno de Hombros'),
        ('Apertura de Dedos'),
        ('Círculos de Antebrazos'),
        ('Toques de Hombro Alternos')
)
select e.nombre as nombre_faltante
  from esperados e
  left join ergovida_db.ejercicios x
    on lower(btrim(x.nombre)) = lower(btrim(e.nombre))
 where x.id is null
 order by e.nombre;

-- Duplicados por nombre normalizado (trim + minúsculas). Debe estar vacío.
select lower(btrim(nombre)) as nombre_normalizado,
       count(*) as filas,
       array_agg(id order by id) as ids
  from ergovida_db.ejercicios
 group by lower(btrim(nombre))
having count(*) > 1
 order by filas desc, nombre_normalizado;

-- ----------------------------------------------------------------------------
-- 8. Duplicados en claves lógicas del backend (deben ser 0)
-- ----------------------------------------------------------------------------
select 'usuarios.correo' as clave, count(*) as grupos_duplicados
  from (select correo from ergovida_db.usuarios group by correo having count(*) > 1) d
union all
select 'usuarios.correo_normalizado', count(*)
  from (select lower(btrim(correo)) from ergovida_db.usuarios group by lower(btrim(correo)) having count(*) > 1) d
union all
select 'dispositivos_push.token', count(*)
  from (select token from ergovida_db.dispositivos_push group by token having count(*) > 1) d
union all
select 'alertas_error.clave', count(*)
  from (select clave from ergovida_db.alertas_error group by clave having count(*) > 1) d
union all
select 'recordatorios_globales_envios', count(*)
  from (select recordatorio_id, usuario_id, fecha from ergovida_db.recordatorios_globales_envios group by 1, 2, 3 having count(*) > 1) d
union all
select 'detalle_rutina', count(*)
  from (select rutina_id, ejercicio_id from ergovida_db.detalle_rutina group by 1, 2 having count(*) > 1) d
union all
select 'estadisticas.usuario_fecha', count(*)
  from (select usuario_id, fecha from ergovida_db.estadisticas group by 1, 2 having count(*) > 1) d
union all
select 'planes.creado_por_huerfano', count(*)
  from ergovida_db.planes_semanales p
  left join ergovida_db.usuarios u on u.id = p.creado_por
 where p.creado_por is not null and u.id is null
union all
select 'plan_ejercicios.plan_huerfano', count(*)
  from ergovida_db.plan_ejercicios pe
  left join ergovida_db.planes_semanales p on p.id = pe.plan_id
 where p.id is null
union all
select 'plan_ejercicios.ejercicio_huerfano', count(*)
  from ergovida_db.plan_ejercicios pe
  left join ergovida_db.ejercicios e on e.id = pe.ejercicio_id
 where e.id is null
 order by clave;

-- ----------------------------------------------------------------------------
-- 9. Huérfanos en las relaciones principales (deben ser 0)
-- ----------------------------------------------------------------------------
select 'pausas.usuario_id' as relacion, count(*) as huerfanos
  from ergovida_db.pausas_realizadas p
  left join ergovida_db.usuarios u on u.id = p.usuario_id
 where p.usuario_id is not null and u.id is null
union all
select 'pausas.ejercicio_id', count(*)
  from ergovida_db.pausas_realizadas p
  left join ergovida_db.ejercicios e on e.id = p.ejercicio_id
 where p.ejercicio_id is not null and e.id is null
union all
select 'detalle_rutina.rutina_id', count(*)
  from ergovida_db.detalle_rutina d
  left join ergovida_db.rutinas r on r.id = d.rutina_id
 where r.id is null
union all
select 'detalle_rutina.ejercicio_id', count(*)
  from ergovida_db.detalle_rutina d
  left join ergovida_db.ejercicios e on e.id = d.ejercicio_id
 where e.id is null
union all
select 'estadisticas.usuario_id', count(*)
  from ergovida_db.estadisticas s
  left join ergovida_db.usuarios u on u.id = s.usuario_id
 where s.usuario_id is not null and u.id is null
union all
select 'horarios.usuario_id', count(*)
  from ergovida_db.horarios h
  left join ergovida_db.usuarios u on u.id = h.usuario_id
 where h.usuario_id is not null and u.id is null
union all
select 'recordatorios_globales_envios.recordatorio_id', count(*)
  from ergovida_db.recordatorios_globales_envios g
  left join ergovida_db.recordatorios_globales r on r.id = g.recordatorio_id
 where r.id is null
union all
select 'recordatorios_globales_envios.usuario_id', count(*)
  from ergovida_db.recordatorios_globales_envios g
  left join ergovida_db.usuarios u on u.id = g.usuario_id
 where u.id is null
union all
select 'solicitudes_ayuda.usuario_id', count(*)
  from ergovida_db.solicitudes_ayuda s
  left join ergovida_db.usuarios u on u.id = s.usuario_id
 where u.id is null
union all
select 'dispositivos_push.usuario_id', count(*)
  from ergovida_db.dispositivos_push d
  left join ergovida_db.usuarios u on u.id = d.usuario_id
 where u.id is null
 order by relacion;

-- ----------------------------------------------------------------------------
-- 10. Secuencias de los id (deben ir por delante del max(id))
-- ----------------------------------------------------------------------------
select schemaname, sequencename, last_value
  from pg_sequences
 where schemaname = 'ergovida_db'
 order by sequencename;

with identidades as (
    select c.table_name
      from information_schema.columns c
     where c.table_schema = 'ergovida_db'
       and c.column_name = 'id'
       and c.is_identity = 'YES'
)
select i.table_name,
       pg_get_serial_sequence(format('ergovida_db.%I', i.table_name), 'id') as secuencia,
       (xpath(
           '/row/max/text()',
           query_to_xml(
               format('select max(id) as max from ergovida_db.%I', i.table_name),
               false, true, ''
           )
       ))[1]::text::bigint as max_id
  from identidades i
 order by i.table_name;

-- ----------------------------------------------------------------------------
-- 11. Estado del plan semanal (si ya hay versiones guardadas)
-- ----------------------------------------------------------------------------
select id, modo, semana_inicio, vigente_desde, activo, creado_por
  from ergovida_db.planes_semanales
 order by vigente_desde desc, id desc
 limit 10;
