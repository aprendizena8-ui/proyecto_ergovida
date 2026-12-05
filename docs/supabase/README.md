# Supabase · Esquema, planificador y migración

## 0. Esquema oficial: `ergovida_db`

`ergovida_db` es el esquema oficial: contiene los datos reales y las llaves
foráneas. El esquema `public` queda intacto como respaldo; los scripts nuevos
no lo leen ni lo escriben.

Para el esquema oficial ejecuta, en este orden:

| # | Archivo | Qué hace |
| --- | --- | --- |
| 1 | `docs/supabase/ergovida_db_completar.sql` | Crea en `ergovida_db` las tablas y columnas que falten, índices y restricciones seguras. No borra datos ni toca `public`. |
| 2 | `docs/supabase/plan_semanal_ergovida_db.sql` | Crea `planes_semanales` y `plan_ejercicios` con FKs a `ergovida_db.usuarios` y `ergovida_db.ejercicios`, índices y RLS. |
| 3 | `docs/supabase/ergovida_db_auditoria.sql` | Verificación de solo lectura: tablas/columnas, RLS, FKs, catálogo de ejercicios, duplicados, huérfanos y secuencias. |

Los scripts 1 y 2 son idempotentes. El script 3 no modifica nada.

### Verificar el catálogo de ejercicios

1. En el SQL Editor: `select count(*) from ergovida_db.ejercicios;` debe dar
   al menos 20.
2. `ergovida_db_auditoria.sql` (sección 7) lista los 20 nombres que espera
   `EjercicioSeeder` y que aún falten, además de cualquier duplicado por
   `lower(btrim(nombre))`.
3. `EjercicioSeeder` corre en cada arranque del backend: lee todos los nombres,
   los normaliza con `trim().toLowerCase()` y solo inserta los que no existen.
   No actualiza ni duplica los ya presentes.
4. `ergovida_db_completar.sql` crea el índice único
   `ejercicios_nombre_lower_uk` (solo si no hay duplicados), que refuerza esa
   regla en la base de datos.

> Ejecuta los scripts antes de desplegar en Render: si `ergovida_db` no existe,
> la conexión del backend falla al iniciar.

> `backend/sql/ergovida_db_complementos.sql` y
> `docs/supabase/verificacion_ergovida_db.sql` son versiones anteriores del
> mismo trabajo. Usa los tres archivos de la tabla anterior; los otros quedan
> solo como referencia histórica.

## 1. Respaldo en `public` (solo referencia histórica)

Estos scripts crean el mismo modelo en `public`. Ya **no** son el camino
oficial: solo se usan si necesitas reconstruir el respaldo. No los ejecutes
contra `ergovida_db`; para eso usa los tres archivos de la sección 0.

| # | Archivo | Qué crea |
| --- | --- | --- |
| 1 | `backend/sql/00_base_ergovida.sql` | Tablas base (`usuarios`, `ejercicios`, `rutinas`, `detalle_rutina`, `horarios`, `pausas_realizadas`, `estadisticas`, `codigos_verificacion`, `system_logs`) |
| 2 | `backend/sql/recordatorios_globales.sql` | `recordatorios_globales`, `recordatorios_globales_envios` |
| 3 | `backend/sql/alertas_soporte_push.sql` | `correos_administradores`, `solicitudes_ayuda`, `dispositivos_push`, `alertas_error`, `recordatorios_envios_historial` |
| 4 | `backend/sql/canal_recordatorios_globales.sql` | Columna `canal` en `recordatorios_globales` |
| 5 | `backend/sql/tipo_actividad_migracion.sql` | Columna `tipo` en `pausas_realizadas` |
| 6 | `docs/supabase/plan_semanal.sql` | `planes_semanales`, `plan_ejercicios` y RLS del planificador |

Todos son idempotentes y solo crean/agregan objetos. No borran datos.

El detalle de por qué ese orden está en `backend/sql/README.md`.

## 2. Migración de datos desde Aiven

La guía completa está en `docs/supabase/MIGRACION_AIVEN.md`:

- Conteos de control antes y después.
- Revisión de columnas que deben existir en Aiven.
- Migración automática con `pgloader` (plantilla
  `docs/supabase/aiven_a_supabase.load`).
- Alternativa manual con CSV + `psql`.
- Reajuste de secuencias de los `id`.
- Validación de duplicados y huérfanos.
- Pasos para conectar Render y GitHub Actions.

Los scripts originales de MySQL quedaron archivados en `backend/sql/mysql/`
solo como referencia. No se ejecutan en Supabase.

## 3. Variables de entorno del backend (Render / local)

| Variable | Ejemplo | Descripción |
| --- | --- | --- |
| `DB_URL` | `jdbc:postgresql://aws-0-us-east-1.pooler.supabase.com:6543/postgres?sslmode=require&currentSchema=ergovida_db` | Cadena JDBC del pooler de Supabase. |
| `DB_USER` | `postgres.abcdefghijkl` | Usuario de la base. |
| `DB_PASSWORD` | `********` | Contraseña de la base. |
| `DB_SCHEMA` | `ergovida_db` | Esquema oficial. Tiene valor por defecto en `application.properties`. |

`currentSchema=ergovida_db` en `DB_URL` es opcional si defines `DB_SCHEMA`.
El backend aplica `spring.jpa.properties.hibernate.default_schema` (califica
cada tabla como `ergovida_db.*`) y además `spring.datasource.hikari.schema`.
El primero es el mecanismo robusto: funciona incluso con el pooler de
transacciones, donde un `search_path` de sesión puede no conservarse.

No se necesita `SUPABASE_SERVICE_ROLE_KEY` con esta integración: el backend
habla PostgreSQL por JDBC. Si en el futuro se usa el cliente de Supabase, esa
clave debe quedar **solo** en variables de entorno del backend, nunca en Flutter.

## 4. Scheduler de recordatorios (GitHub Actions)

`.github/workflows/recordatorios.yml` instala `psycopg[binary]` y ejecuta
`backend/scripts/enviar_recordatorios.py` contra PostgreSQL.

Los secretos existentes conservan su nombre, pero `DB_URL` debe ser PostgreSQL:

| Secreto | Ejemplo |
| --- | --- |
| `DB_URL` | `jdbc:postgresql://HOST:6543/postgres?sslmode=require` |
| `DB_USER` | `postgres.PROYECTO` |
| `DB_PASSWORD` | `********` |
| `DB_SCHEMA` (opcional) | `ergovida_db` |

También se aceptan formatos `postgresql://...` y `postgres://...`. El workflow
usa `ergovida_db` por defecto; el script califica las tablas con ese esquema y
además fija `search_path` en la conexión.

## 5. Zona horaria

El "día" del plan se calcula siempre en `America/Bogota`, tanto en el backend
(`PlanSemanalResolver`) como en el scheduler (`TZ_RECORDATORIOS`).

Las columnas que el backend maneja como `LocalDateTime` usan
`timestamp without time zone`; las columnas del plan que maneja como `Instant`
usan `timestamptz`.

## 6. RLS del planificador

`plan_semanal_ergovida_db.sql` activa RLS en
`ergovida_db.planes_semanales` y `ergovida_db.plan_ejercicios`:

- Lectura para usuarios autenticados.
- Escritura solo para el rol `LIDER_SST`, validado con la función
  `ergovida_db.es_lider_sst()`.
- Permisos de esquema/tabla para `authenticated`; RLS sigue limitando las filas.

Si expones el esquema en PostgREST, recuerda agregarlo a los esquemas expuestos
del proyecto. El backend no depende de PostgREST: usa JDBC con el usuario de la
base.

> No expongas `ergovida_db` completo en PostgREST: solo `planes_semanales` y
> `plan_ejercicios` tienen RLS. Las demás tablas contienen datos personales y
> están pensadas para el backend por JDBC.

El backend sigue escribiendo con el usuario de la base (dueño de las tablas),
así que no depende de estas políticas. Son la defensa adicional para accesos
directos con la clave pública.

## 7. MySQL remanente

- `backend/sql/mysql/` conserva los scripts originales solo como referencia
  para entender el esquema de Aiven. No se ejecutan en Supabase.
- `proyecto_ergovida/` es la copia duplicada obsoleta; incluye su propio
  `application.properties` y `pom.xml` con MySQL. No editar esa copia.
- El código activo del backend ya usa el driver PostgreSQL; solo quedan
  referencias históricas en la documentación de migración.
