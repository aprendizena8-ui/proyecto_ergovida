# Supabase · Esquema, planificador y migración

## 1. Orden de ejecución en el SQL Editor

Ejecuta los scripts completos, uno por uno:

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
| `DB_URL` | `jdbc:postgresql://aws-0-us-east-1.pooler.supabase.com:6543/postgres?sslmode=require` | Cadena JDBC del pooler de Supabase. |
| `DB_USER` | `postgres.abcdefghijkl` | Usuario de la base. |
| `DB_PASSWORD` | `********` | Contraseña de la base. |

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

También se aceptan formatos `postgresql://...` y `postgres://...`.

## 5. Zona horaria

El "día" del plan se calcula siempre en `America/Bogota`, tanto en el backend
(`PlanSemanalResolver`) como en el scheduler (`TZ_RECORDATORIOS`).

Las columnas que el backend maneja como `LocalDateTime` usan
`timestamp without time zone`; las columnas del plan que maneja como `Instant`
usan `timestamptz`.

## 6. RLS del planificador

`plan_semanal.sql` activa RLS en `planes_semanales` y `plan_ejercicios`:

- Lectura para usuarios autenticados.
- Escritura solo para el rol `LIDER_SST`, validado con la función
  `public.es_lider_sst()`.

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
