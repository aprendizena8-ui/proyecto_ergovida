# Migración de Aiven MySQL a Supabase PostgreSQL

Guía para pasar los datos reales de ErgoVida (usuarios, ejercicios, rutinas,
pausas, estadísticas, recordatorios e historial) desde **Aiven MySQL** a
**Supabase PostgreSQL** sin perder los `id` ni el historial.

> Regla de oro: primero se crea el esquema en Supabase, después se copian los
> datos y al final se reajustan las secuencias. Nunca ejecutes los scripts de
> `backend/sql/mysql/` en Supabase.

---

## 1. Antes de tocar datos

1. Haz un **backup/snapshot de Aiven** y confirma que puedes restaurarlo.
2. Programa una **ventana de mantenimiento**: detén el backend de Render y el
   workflow de recordatorios para que nadie escriba en Aiven durante la copia.
3. Crea un proyecto Supabase **vacío** (o usa uno sin datos reales). No mezcles
   una migración con datos de pruebas.
4. Ten a mano:
   - Aiven: host, puerto, usuario, contraseña y nombre de la base
     (normalmente `defaultdb`).
   - Supabase: host del pooler, usuario `postgres.<proyecto>`, contraseña y
     base `postgres`.
5. Guarda los conteos de filas de Aiven antes de exportar (ver paso 4). Serán
   tu lista de control.

---

## 2. Crear el esquema en Supabase

En el **SQL Editor** de Supabase ejecuta, en este orden:

| # | Archivo | Contenido |
| --- | --- | --- |
| 1 | `backend/sql/00_base_ergovida.sql` | Tablas base: usuarios, ejercicios, rutinas, detalle_rutina, horarios, pausas_realizadas, estadisticas, codigos_verificacion, system_logs |
| 2 | `backend/sql/recordatorios_globales.sql` | recordatorios_globales y sus envíos |
| 3 | `backend/sql/alertas_soporte_push.sql` | correos_administradores, solicitudes_ayuda, dispositivos_push, alertas_error, recordatorios_envios_historial |
| 4 | `backend/sql/canal_recordatorios_globales.sql` | Columna `canal` |
| 5 | `backend/sql/tipo_actividad_migracion.sql` | Columna `tipo` en pausas_realizadas |
| 6 | `docs/supabase/plan_semanal.sql` | Planificador semanal y RLS |

Los scripts 1 a 5 son idempotentes y no borran datos. El script 6 crea las
tablas del plan semanal; si vas a usar `pgloader` con `truncate`, déjalo para
después de la migración.

Verifica que existan las 18 tablas:

```sql
select table_name
  from information_schema.tables
 where table_schema = 'public'
 order by table_name;
```

---

## 3. Revisar el esquema de Aiven

Antes de exportar, compara las columnas de Aiven con las que espera el backend:

```sql
-- Ejecutar en Aiven (MySQL)
select table_name, column_name, column_type, is_nullable, column_default
  from information_schema.columns
 where table_schema = database()
 order by table_name, ordinal_position;
```

Revisa especialmente que existan y estén llenas:

- `usuarios.recordatorios_correo`
- `horarios.ultimo_envio`
- `recordatorios_globales.canal`
- `pausas_realizadas.tipo`

Si alguna falta en Aiven, ejecuta el script MySQL correspondiente de
`backend/sql/mysql/` **en Aiven** antes de exportar. Así los datos viajan
completos y las columnas `NOT NULL` de Supabase no fallan.

También revisa si Aiven tiene columnas que **no** están en el esquema nuevo.
Si la app las usa, agrégalas a la tabla de Supabase antes de importar. Si no
las usa nadie, puedes omitirlas, pero hazlo consciente.

---

## 4. Conteos de control

Ejecuta esto en **Aiven** y guarda el resultado. Después lo repetirás en
Supabase para comparar.

```sql
select 'usuarios' as tabla, count(*) as filas from usuarios
union all select 'ejercicios', count(*) from ejercicios
union all select 'rutinas', count(*) from rutinas
union all select 'detalle_rutina', count(*) from detalle_rutina
union all select 'horarios', count(*) from horarios
union all select 'pausas_realizadas', count(*) from pausas_realizadas
union all select 'estadisticas', count(*) from estadisticas
union all select 'codigos_verificacion', count(*) from codigos_verificacion
union all select 'system_logs', count(*) from system_logs
union all select 'recordatorios_globales', count(*) from recordatorios_globales
union all select 'recordatorios_globales_envios', count(*) from recordatorios_globales_envios
union all select 'correos_administradores', count(*) from correos_administradores
union all select 'solicitudes_ayuda', count(*) from solicitudes_ayuda
union all select 'dispositivos_push', count(*) from dispositivos_push
union all select 'alertas_error', count(*) from alertas_error
union all select 'recordatorios_envios_historial', count(*) from recordatorios_envios_historial
order by tabla;
```

Revisa duplicados que chocarían con los índices únicos de Supabase:

```sql
-- Correos duplicados (exactos)
select correo, count(*) from usuarios group by correo having count(*) > 1;

-- Correos que solo difieren en mayúsculas o espacios
select lower(trim(correo)) as correo_normalizado, count(*) as filas
  from usuarios
 group by lower(trim(correo))
having count(*) > 1;

-- Tokens push duplicados
select token, count(*) from dispositivos_push group by token having count(*) > 1;

-- Claves de alerta duplicadas
select clave, count(*) from alertas_error group by clave having count(*) > 1;

-- Envíos globales duplicados
select recordatorio_id, usuario_id, fecha, count(*)
  from recordatorios_globales_envios
 group by recordatorio_id, usuario_id, fecha
having count(*) > 1;

-- Detalle de rutina duplicado (choca con la PK compuesta)
select rutina_id, ejercicio_id, count(*)
  from detalle_rutina
 group by rutina_id, ejercicio_id
having count(*) > 1;
```

Si hay duplicados, corrígelos en Aiven (o decide cuál fila conservar) antes de
migrar. Si no, la carga fallará en el primer índice único.

La app normaliza el correo a minúsculas al iniciar sesión. Si no hay
duplicados normalizados, deja los correos listos en Aiven antes de exportar:

```sql
update usuarios
   set correo = lower(trim(correo))
 where correo <> lower(trim(correo));
```

---

## 5. Opción A: migrar con pgloader (recomendada)

`pgloader` copia tabla por tabla, convierte tipos y respeta los `id`.
La plantilla está en `docs/supabase/aiven_a_supabase.load`.

### 5.1. Editar la plantilla

Reemplaza en `docs/supabase/aiven_a_supabase.load`:

- `AIVEN_USER`, `AIVEN_PASSWORD`, `AIVEN_HOST`, `AIVEN_PORT`, `AIVEN_DB`
- `SUPABASE_USER`, `SUPABASE_PASSWORD`, `SUPABASE_HOST`

No dejes contraseñas reales en el archivo ni lo subas con ellas al repo.

### 5.2. Evitar el choque del correo administrador inicial

El script `alertas_soporte_push.sql` inserta
`ergovida.sena@gmail.com`. Si Aiven también lo tiene, la carga chocará con el
índice único. Antes de pgloader ejecuta en Supabase:

```sql
delete from public.correos_administradores
 where correo = 'ergovida.sena@gmail.com';
```

Después de la carga vuelve a ejecutar el `insert ... on conflict do nothing`
del final de `alertas_soporte_push.sql` (o vuelve a correr ese script, que es
idempotente).

### 5.3. Ejecutar pgloader

Con Docker (Windows/macOS/Linux):

```powershell
docker run --rm -v "${PWD}/docs/supabase:/work" dimitri/pgloader:latest pgloader /work/aiven_a_supabase.load
```

Sin Docker, instala pgloader en WSL/Linux y ejecuta:

```bash
pgloader docs/supabase/aiven_a_supabase.load
```

Prueba primero en seco:

```bash
pgloader --dry-run docs/supabase/aiven_a_supabase.load
```

### 5.4. Si pgloader no conecta por SSL

Aiven exige TLS. La plantilla usa `?sslmode=require`. Si tu versión de
pgloader no lo acepta, cambia el `FROM` por una URL JDBC (pgloader v4):

```
FROM jdbc:mysql://AIVEN_HOST:AIVEN_PORT/AIVEN_DB?user=AIVEN_USER&password=AIVEN_PASSWORD&sslMode=REQUIRED&serverTimezone=America/Bogota
```

Para pgloader v3 prueba con:

```
FROM mysql://AIVEN_USER:AIVEN_PASSWORD@AIVEN_HOST:AIVEN_PORT/AIVEN_DB?useSSL=true
```

Si aun así falla, usa la Opción B (CSV + `psql`), que usa el cliente `mysql`
oficial y maneja TLS sin problema.

### 5.5. Qué hace la plantilla

- `data only`: no crea ni borra tablas; solo copia datos.
- `disable triggers`: evita problemas de orden con `detalle_rutina`; al final
  valida huérfanos con las consultas del paso 7.
- `CAST datetime/timestamp to timestamp`: conserva la hora local de Bogotá en
  las columnas `timestamp` (sin zona), igual que el backend.
- Incluye solo las 16 tablas de datos. No toca `planes_semanales` ni
  `plan_ejercicios`.

---

## 6. Opción B: migrar con CSV + psql

Úsala si no puedes instalar pgloader o si Aiven TLS se resiste.

### 6.1. Exportar desde Aiven

Puedes usar DBeaver, MySQL Workbench o el cliente `mysql`.

Recomendaciones:

- Exporta en **UTF-8**.
- Fechas en formato `YYYY-MM-DD HH:MM:SS`.
- Booleanos como `true` / `false` (no `1` / `0`).
- Incluye la columna `id`.
- Guarda cada tabla en un archivo separado, por ejemplo
  `C:/migracion/usuarios.csv`.

Con DBeaver: clic derecho en la tabla → **Export Data** → CSV → marcar
“Column names in first row” si vas a importar con `header true`.

Con `mysql` CLI, el modo `--batch` genera TSV (tabuladores). Si usas TSV,
importa con `format text, delimiter E'\t', null 'NULL'`. Ejemplo para
`usuarios`:

```bash
mysql --host=AIVEN_HOST --port=AIVEN_PORT --user=AIVEN_USER --password \
  --database=defaultdb --batch --skip-column-names \
  --execute="select id, nombre, correo, password, rol, foto_perfil, avatar, \
  if(activo,'true','false'), if(notificaciones,'true','false'), \
  if(recordatorios,'true','false'), if(recordatorios_correo,'true','false') \
  from usuarios order by id" > usuarios.tsv
```

### 6.2. Importar en Supabase

Instala `psql` (viene con PostgreSQL o con Supabase CLI). La conexión debe ser
la del **session pooler** o la directa, no la del transaction pooler:

```powershell
psql "postgresql://SUPABASE_USER:SUPABASE_PASSWORD@SUPABASE_HOST:5432/postgres?sslmode=require" -c "\copy public.usuarios (id, nombre, correo, password, rol, foto_perfil, avatar, activo, notificaciones, recordatorios, recordatorios_correo) from 'C:/migracion/usuarios.csv' with (format csv, header true, null '')"
```

Repite el patrón para cada tabla, en este orden:

| Tabla | Columnas |
| --- | --- |
| `usuarios` | `id, nombre, correo, password, rol, foto_perfil, avatar, activo, notificaciones, recordatorios, recordatorios_correo` |
| `ejercicios` | `id, nombre, descripcion, duracion, categoria` |
| `rutinas` | `id, nombre, descripcion` |
| `detalle_rutina` | `rutina_id, ejercicio_id` |
| `horarios` | `id, usuario_id, hora, ultimo_envio` |
| `pausas_realizadas` | `id, usuario_id, ejercicio_id, fecha, completada, tipo` |
| `estadisticas` | `id, usuario_id, pausas_realizadas, minutos_activos, fecha` |
| `codigos_verificacion` | `id, correo, codigo, fecha_creacion, usado, expira_en` |
| `system_logs` | `id, fecha_hora, nivel, origen_ip, mensaje` |
| `recordatorios_globales` | `id, hora, dias_semana, mensaje, activo, canal, creado_por, fecha_creacion` |
| `recordatorios_globales_envios` | `id, recordatorio_id, usuario_id, fecha` |
| `correos_administradores` | `id, correo, nombre, activo, fecha_creacion` |
| `solicitudes_ayuda` | `id, usuario_id, nombre, correo, rol, asunto, descripcion, estado, fecha_creacion, fecha_resolucion` |
| `dispositivos_push` | `id, usuario_id, token, plataforma, activo, fecha_registro, fecha_actualizacion` |
| `alertas_error` | `id, clave, tipo, modulo, mensaje, veces, primera_vez, ultimo_envio` |
| `recordatorios_envios_historial` | `id, tipo_recordatorio, recordatorio_id, horario_id, usuario_id, canal, exito, error, fecha, fecha_hora` |

Si usas Supabase **Table Editor → Import data from CSV**, importa primero las
tablas sin llaves foráneas y deja `detalle_rutina` para el final. Si el editor
no permite importar la columna `id`, usa `psql`.

> `\copy` lee el archivo desde **tu máquina**, no desde el servidor. Por eso
> funciona con el SQL Editor cerrado y con rutas locales.

---

## 7. Reajustar las secuencias de los `id`

Al importar ids explícitos, las secuencias de identidad se quedan atrás. Si no
las reajustas, el primer `insert` nuevo fallará con “duplicate key”.

Ejecuta en Supabase:

```sql
do $$
declare
    r record;
    v_seq text;
    v_max bigint;
begin
    for r in
        select c.table_name
          from information_schema.columns c
          join information_schema.tables t
            on t.table_schema = c.table_schema
           and t.table_name = c.table_name
         where c.table_schema = 'public'
           and c.column_name = 'id'
           and c.is_identity = 'YES'
           and t.table_type = 'BASE TABLE'
         order by c.table_name
    loop
        v_seq := pg_get_serial_sequence(format('public.%I', r.table_name), 'id');
        if v_seq is not null then
            execute format('select coalesce(max(id), 0) from public.%I', r.table_name)
               into v_max;
            perform setval(v_seq, greatest(v_max, 1), v_max > 0);
        end if;
    end loop;
end $$;
```

Verifica un par de tablas:

```sql
select last_value, is_called
  from public.usuarios_id_seq;
```

---

## 8. Validar la migración

### 8.1. Conteos

Ejecuta el mismo bloque del paso 4 en Supabase. Los números deben coincidir
tabla por tabla. Si una tabla tiene menos filas, revisa el log de pgloader o
el archivo `reject.dat`.

### 8.2. Huérfanos

```sql
select 'pausas.usuario_id' as relacion, count(*) as huerfanos
  from public.pausas_realizadas p
  left join public.usuarios u on u.id = p.usuario_id
 where p.usuario_id is not null and u.id is null
union all
select 'pausas.ejercicio_id', count(*)
  from public.pausas_realizadas p
  left join public.ejercicios e on e.id = p.ejercicio_id
 where p.ejercicio_id is not null and e.id is null
union all
select 'detalle_rutina.rutina_id', count(*)
  from public.detalle_rutina d
  left join public.rutinas r on r.id = d.rutina_id
 where r.id is null
union all
select 'detalle_rutina.ejercicio_id', count(*)
  from public.detalle_rutina d
  left join public.ejercicios e on e.id = d.ejercicio_id
 where e.id is null
union all
select 'estadisticas.usuario_id', count(*)
  from public.estadisticas s
  left join public.usuarios u on u.id = s.usuario_id
 where s.usuario_id is not null and u.id is null
union all
select 'horarios.usuario_id', count(*)
  from public.horarios h
  left join public.usuarios u on u.id = h.usuario_id
 where h.usuario_id is not null and u.id is null;
```

Todos los conteos deben ser `0`.

### 8.3. Duplicados que rompen la app

```sql
-- Si hay duplicados en estadisticas, la consulta diaria puede fallar.
select usuario_id, fecha, count(*)
  from public.estadisticas
 group by usuario_id, fecha
having count(*) > 1;
```

Si aparecen duplicados, consolídalos antes de usar la app:

```sql
-- Ejemplo: conservar la fila de menor id y sumar los valores.
with consolidado as (
    select usuario_id, fecha,
           sum(coalesce(pausas_realizadas, 0)) as pausas,
           sum(coalesce(minutos_activos, 0)) as minutos,
           min(id) as id_ganador
      from public.estadisticas
     group by usuario_id, fecha
)
update public.estadisticas e
   set pausas_realizadas = c.pausas,
       minutos_activos = c.minutos
  from consolidado c
 where e.id = c.id_ganador;

delete from public.estadisticas e
 using (
    select id,
           row_number() over (
             partition by usuario_id, fecha
             order by id
           ) as rn
      from public.estadisticas
 ) d
 where e.id = d.id
   and d.rn > 1;
```

Cuando ya no haya duplicados, protege la tabla para que no vuelvan a aparecer:

```sql
create unique index if not exists estadisticas_usuario_fecha_uk
    on public.estadisticas (usuario_id, fecha);
```

### 8.4. Pruebas funcionales

1. `GET /api/health` debe responder `database: UP`.
2. Inicia sesión con un usuario real de Aiven.
3. Abre la lista de usuarios del Líder SST y compara pausas/estadísticas.
4. Abre el plan semanal, guarda un plan de prueba y confirma que el usuario
   ve la meta del día.
5. Revisa que las pausas nuevas sigan creando filas en `pausas_realizadas` y
   `estadisticas`.
6. Si usas notificaciones, prueba un recordatorio personal y uno global.

---

## 9. Conectar Render y GitHub Actions

En Render, configura:

```text
DB_URL=jdbc:postgresql://SUPABASE_HOST:6543/postgres?sslmode=require
DB_USER=postgres.PROYECTO
DB_PASSWORD=********
```

En GitHub Actions, los secretos `DB_URL`, `DB_USER` y `DB_PASSWORD` deben
apuntar a Supabase. El scheduler acepta `jdbc:postgresql://`, `postgresql://`
y `postgres://`.

No pongas la service role key en Flutter. La app no se conecta directo a
Supabase; sigue usando el backend.

---

## 10. Cierre y reversa

- Deja Aiven en **solo lectura** durante unos días. No escribas en las dos
  bases a la vez.
- Conserva el snapshot de Aiven hasta validar login, estadísticas, plan y
  recordatorios.
- Si algo falla, vuelve a apuntar `DB_URL` a Aiven y restaura el snapshot.
- Cuando todo esté validado, apaga o elimina el servicio de Aiven.

---

## 11. Tablas que deben quedar

Después de los scripts y la migración, el esquema `public` debe tener:

```text
alertas_error
codigos_verificacion
correos_administradores
detalle_rutina
dispositivos_push
ejercicios
estadisticas
horarios
pausas_realizadas
plan_ejercicios
planes_semanales
recordatorios_envios_historial
recordatorios_globales
recordatorios_globales_envios
rutinas
solicitudes_ayuda
system_logs
usuarios
```

Las tablas del plan (`planes_semanales`, `plan_ejercicios`) se crean con
`docs/supabase/plan_semanal.sql` y no se migran desde Aiven: son nuevas.
